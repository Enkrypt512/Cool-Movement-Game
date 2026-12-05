#!/usr/bin/env bash
# Run the game on Linux and macOS.
#
# Usage:
#   "./Run Game (Linux+Mac).sh" [--Headless/-h/-H] [Game arguments...]
#
# With no options the game opens a window. Any argument that is not --headless
# is handed straight to the game, so the dedicated server flags work here too.
# The script prefers the exported build for this platform; if it is missing it
# falls back to the Godot binary. Set Godot or GODOT_BINARY to override the
# binary used.
set -uo pipefail
cd "$(dirname "$0")"

Headless=0
Game_Arguments=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        --Headless|-h|-H) Headless=1; shift ;;
        --help|-h)
            Script_Name="$(basename "$0")"
            awk -v script_name="$Script_Name" '
                NR>1 && /^#/ {
                    line = $0
                    sub(/^# ?/, "", line)
                    gsub(/export_all\.sh|run_dedicated_server\.sh|run_game\.sh|test_game\.sh|Export All \(Linux\)\.sh|Run Dedicated Server \(Linux\)\.sh|Run game \(Linux\)\.sh|Run Game \(Linux\+Mac\)\.sh|Test game \(Linux\)\.sh/, script_name, line)
                    print line
                    next
                }
                NR>1 && !/^#/ { exit }
            ' "$0"
            exit 0
            ;;
        *) Game_Arguments+=("$1"); shift ;;
    esac
done

Godot_Flags=""
if [[ "$Headless" -eq 1 ]]; then
    Godot_Flags="--headless"
fi

# Match the architecture suffix used by export_presets.cfg for this host.
case "$(uname -m)" in
    x86_64|amd64)         Architecture_Suffix="x86_64" ;;
    aarch64|arm64)        Architecture_Suffix="arm64" ;;
    i386|i686)            Architecture_Suffix="x86_32" ;;
    armv6l|armv7l|armv8l) Architecture_Suffix="arm32" ;;
    *)                    Architecture_Suffix="x86_64" ;;
esac

# The exported build is preferred, since that is what a player runs. On macOS
# the export is a .app bundle, so the executable inside it is what runs here.
# The Linux candidates keep builds made before the architecture suffix working.
for Candidate in \
    "Builds/Linux/Cool Movement Game.$Architecture_Suffix" \
    "Builds/Linux/Cool Movement Game" \
    "Builds/MacOS/Cool Movement Game.app/Contents/MacOS/Cool Movement Game" \
    "Builds/macOS/Cool Movement Game.app/Contents/MacOS/Cool Movement Game"; do
    if [[ -f "$Candidate" && -x "$Candidate" ]]; then
        echo "Using exported build: $Candidate ${Game_Arguments[*]}"
        "$Candidate" $Godot_Flags -- "${Game_Arguments[@]}"
        exit 0
    fi
done

# Resolve the Godot binary: $Godot, then $GODOT_BINARY, then $PATH, then the
# usual macOS application folders, then prompt.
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

echo "Using: $Godot_Binary $Godot_Flags --path . ${Game_Arguments[*]}"
"$Godot_Binary" $Godot_Flags --path . "${Game_Arguments[@]}"
