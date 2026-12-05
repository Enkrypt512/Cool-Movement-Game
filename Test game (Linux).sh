#!/usr/bin/env bash
# Run every headless test suite.
#
# Usage:
#   ./Test game (Linux).sh [-h|--help]
#
# Runs the editor parse scan, then every Tests/*.tscn scene headlessly. Each
# suite prints its own checks; this script reports a per suite pass or fail and
# exits non zero if any suite fails or leaves a script error behind. Set Godot
# or GODOT_BINARY to override the Godot binary used.
set -uo pipefail
cd "$(dirname "$0")"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --help|-h) 
            Script_Name="$(basename "$0")"
            awk -v script_name="$Script_Name" '
                NR>1 && /^#/ {
                    line = $0
                    sub(/^# ?/, "", line)
                    gsub(/export_all\.sh|run_dedicated_server\.sh|run_game\.sh|test_game\.sh|Export All \(Linux\)\.sh|Run Dedicated Server \(Linux\)\.sh|Run Game \(Linux\+Mac\)\.sh|Test game \(Linux\)\.sh/, script_name, line)
                    print line
                    next
                }
                NR>1 && !/^#/ { exit }
            ' "$0"
            exit 0
            ;;
        *) echo "Unknown argument: $1" >&2; exit 1 ;;
    esac
done

# Resolve the Godot binary: $Godot, then $GODOT_BINARY, then $PATH, then prompt.
Godot_Binary="${Godot:-${GODOT_BINARY:-}}"
if [[ -z "$Godot_Binary" ]]; then
    echo "OPTIONAL: Put Godot Executable Path Under \$Godot (e.g. export Godot=\"/path/to/godot/binary\")"
    Default_Godot=""
    if command -v godot &>/dev/null; then
        Default_Godot="godot"
    elif command -v godot4 &>/dev/null; then
        Default_Godot="godot4"
    elif [[ -x "/Applications/Godot.app/Contents/MacOS/Godot" ]]; then
        Default_Godot="/Applications/Godot.app/Contents/MacOS/Godot"
    elif [[ -x "$HOME/Applications/Godot.app/Contents/MacOS/Godot" ]]; then
        Default_Godot="$HOME/Applications/Godot.app/Contents/MacOS/Godot"
    fi

    if [[ -n "$Default_Godot" ]]; then
        read -r -p "Enter path to Godot executable (default: $Default_Godot): " Godot_Binary
        Godot_Binary="${Godot_Binary:-$Default_Godot}"
    else
        read -r -p "Enter path to Godot executable: " Godot_Binary
    fi
fi

if [[ -z "$Godot_Binary" ]] || { ! command -v "$Godot_Binary" &>/dev/null && [[ ! -x "$Godot_Binary" && ! -f "$Godot_Binary" ]]; }; then
    echo "No Godot executable found at '$Godot_Binary'" >&2
    exit 1
fi

# A suite that hangs would otherwise stall the run with no output. The stages
# suite is the longest, so the deadline sits above its own watchdog.
Suite_Timeout="${SUITE_TIMEOUT:-420}"
Passed=0
Failed=0
Failed_Names=()

Print_Failures() {
    grep -E "^  FAIL|SCRIPT ERROR|Parse Error" "$1" | sed 's/^/         /' | head -20
}

Finish() {
    echo
    echo "=== Test summary ==="
    echo "  $Passed passed, $Failed failed"
    if [[ $Failed -gt 0 ]]; then
        for Name in "${Failed_Names[@]}"; do
            echo "  [FAIL] $Name"
        done
        exit 1
    fi
    exit 0
}

Scan_Log="$(mktemp)"
echo "=== Parse scan ==="
"$Godot_Binary" --headless --editor --quit > "$Scan_Log" 2>&1
if grep -qE "SCRIPT ERROR|Parse Error" "$Scan_Log"; then
    echo "  [FAIL] parse scan"
    Print_Failures "$Scan_Log"
    Failed=$((Failed + 1))
    Failed_Names+=("parse scan")
else
    echo "  [PASS] parse scan"
    Passed=$((Passed + 1))
fi
rm -f "$Scan_Log"

echo
echo "=== Test suites ==="
for Scene in Tests/*.tscn; do
    if [[ ! -f "$Scene" ]]; then
        continue
    fi
    Suite_Log="$(mktemp)"
    timeout "$Suite_Timeout" "$Godot_Binary" --headless --path . "res://$Scene" > "$Suite_Log" 2>&1
    Status=$?
    if grep -qE "SCRIPT ERROR|Parse Error" "$Suite_Log"; then
        Status=1
    fi
    Summary="$(grep -E "checks, " "$Suite_Log" | tail -1)"
    if [[ $Status -eq 0 ]]; then
        echo "  [PASS] $Scene ${Summary}"
        Passed=$((Passed + 1))
    else
        echo "  [FAIL] $Scene ${Summary}"
        Print_Failures "$Suite_Log"
        Failed=$((Failed + 1))
        Failed_Names+=("$Scene")
    fi
    rm -f "$Suite_Log"
done

Finish
