#!/usr/bin/env bash
# Run one of the developer tools in Tools/ without opening a window.
#
# Usage:
#   ./Use\ Tools\ \(Linux\).sh [tool name|all] [-h|--help]
#
# With no arguments a menu is shown. Pass part of a tool's name to run it
# straight away (./Use\ Tools\ \(Linux\).sh probe),or "all" for the full
# workflow:reimport the map model,rebake the navigation mesh,then probe,
# measure and dump it. Set Godot or GODOT_BINARY to override the Godot
# binary used.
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
                    gsub(/Use Tools\.sh|Use Tools \(Linux\)\.sh/, script_name, line)
                    print line
                    next
                }
                NR>1 && !/^#/ { exit }
            ' "$0"
            exit 0
            ;;
        *) break ;;
    esac
done

# The tools that can be run,empty for the reimport which is a flag rather
# than a scene,plus a one line note on when each one earns its keep.
Tool_Names=(
    "Reimport Map Model"
    "Bake Main Map"
    "Probe Main"
    "Measure Map"
    "Dump Materials"
)
Tool_Scenes=(
    ""
    "Tools/Bake Main Map.tscn"
    "Tools/Probe Main.tscn"
    "Tools/Measure Map.tscn"
    "Tools/Dump Materials.tscn"
)
Tool_Notes=(
    "after editing Main map.glb:runs the import script that scales the model,merges it and adds collision"
    "after changing the map geometry:rebakes the navigation mesh the enemies walk on"
    "after any map change:surfaces,collision,navigation,spawns,car and player at a glance"
    "when judging a layout change:navigation mesh area next to the old arena's"
    "when hunting a material problem:lists every material on the imported map model"
)

# Resolve the Godot binary: $Godot,then $GODOT_BINARY,then $PATH,then prompt.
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

    # Piped input belongs to the menu below,so the path is only asked for
    # when someone is actually sitting at the terminal.
    if [[ -t 0 ]]; then
        if [[ -n "$Default_Godot" ]]; then
            read -r -p "Enter path to Godot executable (default: $Default_Godot): " Godot_Binary
            Godot_Binary="${Godot_Binary:-$Default_Godot}"
        else
            read -r -p "Enter path to Godot executable: " Godot_Binary
        fi
    else
        Godot_Binary="$Default_Godot"
    fi
fi

if [[ -z "$Godot_Binary" ]] || { ! command -v "$Godot_Binary" &>/dev/null && [[ ! -x "$Godot_Binary" && ! -f "$Godot_Binary" ]]; }; then
    echo "No Godot executable found at '$Godot_Binary'" >&2
    exit 1
fi

# Baking a navigation mesh is the slow step,so the deadline sits well above it.
Tool_Timeout="${TOOL_TIMEOUT:-600}"
Requested="${1:-}"

# Pick the tools to run: "all" runs every step in workflow order,everything
# else matches the request against the tool names without caring about case.
Tool_Indexes=()
if [[ -z "$Requested" ]]; then
    echo "Run which tool?"
    for Index in "${!Tool_Names[@]}"; do
        echo "  $((Index + 1))) ${Tool_Names[$Index]} - ${Tool_Notes[$Index]}"
    done
    echo "   0) Quit"
    read -r -p "> " Choice
    if [[ -z "$Choice" || "$Choice" == "0" ]]; then
        exit 0
    fi
    if ! [[ "$Choice" =~ ^[1-5]$ ]]; then
        echo "Unknown choice '$Choice'" >&2
        exit 1
    fi
    Tool_Indexes=($((Choice - 1)))
elif [[ "${Requested,,}" == "all" ]]; then
    Tool_Indexes=(0 1 2 3 4)
else
    for Index in "${!Tool_Names[@]}"; do
        if [[ "${Tool_Names[$Index],,}" == *"${Requested,,}"* ]]; then
            Tool_Indexes+=("$Index")
        fi
    done
    if [[ ${#Tool_Indexes[@]} -eq 0 ]]; then
        echo "No tool matches '$Requested'. Available:" >&2
        for Index in "${!Tool_Names[@]}"; do
            echo "  ${Tool_Names[$Index]}" >&2
        done
        exit 1
    fi
fi

Print_Failures() {
    grep -E "SCRIPT ERROR|Parse Error|ERROR: " "$1" | grep -vE "RID allocations|leaked at exit" | sed 's/^/         /' | head -20
}

Passed=0
Failed=0
Failed_Names=()

for Index in "${Tool_Indexes[@]}"; do
    Tool_Name="${Tool_Names[$Index]}"
    Tool_Scene="${Tool_Scenes[$Index]}"
    Tool_Log="$(mktemp)"
    echo
    echo "=== $Tool_Name ==="
    if [[ -z "$Tool_Scene" ]]; then
        # Reimporting changed assets is what runs Tools/Map Model Import.gd.
        timeout "$Tool_Timeout" "$Godot_Binary" --headless --path . --import > "$Tool_Log" 2>&1
        Status=$?
    else
        timeout "$Tool_Timeout" "$Godot_Binary" --headless --path . "res://$Tool_Scene" > "$Tool_Log" 2>&1
        Status=$?
    fi
    cat "$Tool_Log"
    if [[ $Status -ne 0 ]] || grep -qE "SCRIPT ERROR|Parse Error" "$Tool_Log"; then
        echo "  [FAIL] $Tool_Name"
        Print_Failures "$Tool_Log"
        Failed=$((Failed + 1))
        Failed_Names+=("$Tool_Name")
    else
        echo "  [PASS] $Tool_Name"
        Passed=$((Passed + 1))
    fi
    rm -f "$Tool_Log"
done

echo
echo "=== Tool summary ==="
echo "  $Passed passed, $Failed failed"
if [[ $Failed -gt 0 ]]; then
    for Name in "${Failed_Names[@]}"; do
        echo "  [FAIL] $Name"
    done
    exit 1
fi
exit 0
