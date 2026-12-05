#!/usr/bin/env bash
# Export the game to all configured platforms.
#
# Usage:
#   ./Export All (Linux).sh [--Release/-r/-R|--Debug/-d/-D] [Preset...]
#
# With no preset names, every platform preset in export_presets.cfg is
# exported. Pass preset names to export a subset, e.g. ./export_all.sh Linux macOS.
# Set Godot or GODOT_BINARY to override the Godot binary used.
set -uo pipefail
cd "$(dirname "$0")"

Mode="release"
Selected=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        --Release|-r|-R) Mode="release" ;;
        --Debug|-d|-D)   Mode="debug" ;;
        --help|-h) 
            Script_Name="$(basename "$0")"
            awk -v script_name="$Script_Name" '
                NR>1 && /^#/ {
                    line = $0
                    sub(/^# ?/, "", line)
                    gsub(/export_all\.sh|run_dedicated_server\.sh|Export All \(Linux\)\.sh|Run Dedicated Server \(Linux\)\.sh/, script_name, line)
                    print line
                    next
                }
                NR>1 && !/^#/ { exit }
            ' "$0"
            exit 0
            ;;
        -*) echo "Unknown argument: $1" >&2; exit 1 ;;
        *) Selected+=("$1") ;;
    esac
    shift
done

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
        read -p "Enter path to Godot executable (default: $Default_Godot): " Godot_Binary
        Godot_Binary="${Godot_Binary:-$Default_Godot}"
    else
        read -p "Enter path to Godot executable: " Godot_Binary
    fi
fi

if [[ -z "$Godot_Binary" ]] || { ! command -v "$Godot_Binary" &>/dev/null && [[ ! -x "$Godot_Binary" && ! -f "$Godot_Binary" ]]; }; then
    echo "No Godot Executable Under $Godot_Binary" >&2
    exit 1
fi

Presets=()
while IFS='|' read -r Preset_Name Preset_Path; do
    [[ -z "$Preset_Name" ]] && continue
    Presets+=("$Preset_Name|$Preset_Path")
done < <(awk -F= '
    /^\[preset\./ { in_preset=1 }
    in_preset && /^name=/ { name=$0; sub(/^name="/,"",name); sub(/"$/,"",name) }
    in_preset && /^export_path=/ && name != "" {
        path=$0; sub(/^export_path="/,"",path); sub(/"$/,"",path)
        print name "|" path
        name=""
    }
' export_presets.cfg)

if [[ ${#Presets[@]} -eq 0 ]]; then
    echo "No presets found in export_presets.cfg" >&2
    exit 1
fi

Targets=()
for Preset in "${Presets[@]}"; do
    Preset_Name="${Preset%%|*}"
    if [[ ${#Selected[@]} -eq 0 ]] || [[ " ${Selected[*]} " == *" $Preset_Name "* ]]; then
        Targets+=("$Preset")
    fi
done

if [[ ${#Targets[@]} -eq 0 ]]; then
    echo "No matching presets for: ${Selected[*]}" >&2
    exit 1
fi

Template_Version="$("$Godot_Binary" --version 2>/dev/null | sed 's/\.official.*//')"
Template_DIR="${HOME}/.local/share/godot/export_templates/${Template_Version}"
platform_template() {
    case "$1" in
        "Web") echo "web_release.zip" ;;
        "Windows Desktop"|"Dedicated Server (Windows)") echo "windows_release_x86_64.exe" ;;
        "Linux"|"Dedicated Server (Linux)") echo "linux_release.x86_64" ;;
        "macOS") echo "macos.zip" ;;
        *) echo "" ;;
    esac
}
for Preset in "${Targets[@]}"; do
    Template="$(platform_template "${Preset%%|*}")"
    if [[ -n "$Template" && ! -f "$Template_DIR/$Template" ]]; then
        echo "WARNING: missing export template for ${Preset%%|*}: $Template_DIR/$Template" >&2
    fi
done

Passed=()
Failed=()
for Preset in "${Targets[@]}"; do
    Preset_Name="${Preset%%|*}"
    Output="${Preset#*|}"
    Out_Dir="$(dirname "$Output")"
    mkdir -p "$Out_Dir"
    Prev_Mtime=0
    [[ -f "$Output" ]] && Prev_Mtime="$(stat -c %Y "$Output" 2>/dev/null || echo 0)"
    echo "=== Exporting $Preset_Name ($Mode) ==="
    if "$Godot_Binary" --headless --path . --export-"$Mode" "$Preset_Name"; then
        New_Mtime="$(stat -c %Y "$Output" 2>/dev/null || echo 0)"
        if [[ "$New_Mtime" -gt "$Prev_Mtime" ]] && [[ -s "$Output" ]]; then
            Passed+=("$Preset_Name")
            echo "OK: $Output"
        else
            Failed+=("$Preset_Name")
            echo "ERROR: export ran but output missing or unchanged: $Output" >&2
        fi
    else
        Failed+=("$Preset_Name")
        echo "ERROR: export failed for $Preset_Name" >&2
    fi
done

echo
echo "=== Export summary ($Mode) ==="
for Preset_Name in "${Passed[@]}"; do
    echo "  [PASS] $Preset_Name"
done
for Preset_Name in "${Failed[@]}"; do
    echo "  [FAIL] $Preset_Name"
done
if [[ ${#Failed[@]} -gt 0 ]]; then
    exit 1
fi
exit 0
