#!/usr/bin/env bash
# Start a dedicated server for the game.
#
# Usage:
#   ./Run Dedicated Server (Linux).sh [--Port/-p 8789] [--Password/-P mypass] [--Name/-n/-N "My Server"] \
#                             [--Max-Players/-m/-M 32] [-h|--help]
#
# With no options the server runs on the default port 8789 with no password,
# 32 max players and 5 minute rounds.
# The script prefers the exported dedicated server build; if it is missing it
# falls back to the normal Linux build, then to the Godot binary (set Godot or Godot_Bin if needed).
set -uo pipefail
cd "$(dirname "$0")"

Port=""
Password=""
Name=""
Max_Players_Argument=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --Port|-p)        Port="$2"; shift 2 ;;
        --Password|-P)    Password="$2"; shift 2 ;;
        --Name|-n|-N)        Name="$2"; shift 2 ;;
        --Max-Players|-m|-M) Max_Players_Argument="$2"; shift 2 ;;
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
        *) echo "Unknown argument: $1" >&2; exit 1 ;;
    esac
done

Args=("--dedicated")
if [[ -n "$Port" ]]; then
    Args+=("--port" "$Port")
fi
if [[ -n "$Password" ]]; then
    Args+=("--password" "$Password")
fi
if [[ -n "$Name" ]]; then
    Args+=("--name" "$Name")
fi
if [[ -n "$Max_Players_Argument" ]]; then
    Args+=("--max-players" "$Max_Players_Argument")
fi

Server_Port="${Port:-8789}"
Primary_Internet_Protocol_Address=""
Primary_Internet_Protocol_Address=$(ip route get 1.1.1.1 2>/dev/null | grep -oP 'src \K[0-9.]+' | head -n 1)
if [[ -z "$Primary_Internet_Protocol_Address" ]]; then
    while read -r Address; do
        [[ -z "$Address" || "$Address" == *:* || "$Address" == 127.* ]] && continue
        Primary_Internet_Protocol_Address="$Address"
        break
    done < <(hostname -I 2>/dev/null)
fi
[[ -z "$Primary_Internet_Protocol_Address" ]] && Primary_Internet_Protocol_Address="127.0.0.1"
Endpoint="[$Primary_Internet_Protocol_Address:$Server_Port]"

Server_Process_Identifier=""
# Match the architecture suffix used by export_presets.cfg for this host.
case "$(uname -m)" in
    x86_64|amd64)         Architecture_Suffix="x86_64" ;;
    aarch64|arm64)        Architecture_Suffix="arm64" ;;
    i386|i686)            Architecture_Suffix="x86_32" ;;
    armv6l|armv7l|armv8l) Architecture_Suffix="arm32" ;;
    *)                 Architecture_Suffix="x86_64" ;;
esac
# First entry is what export_presets.cfg writes; the second keeps builds made
# by older naming working; the rest fall back to the normal game build.
for Candidate in \
    "Builds/Dedicated Server (Linux)/Cool Movement Server.$Architecture_Suffix" \
    "Builds/Dedicated Server/Cool Movement Dedicated Server.$Architecture_Suffix" \
    "Builds/Linux/Cool Movement Game.$Architecture_Suffix" \
    "Builds/Linux/Cool Movement Game"; do
    if [[ -f "$Candidate" && -x "$Candidate" ]]; then
        echo "Dedicated server started on: $Endpoint"
        echo "Using exported build: $Candidate ${Args[*]}"
        "$Candidate" -- "${Args[@]}" &
        Server_Process_Identifier=$!
        break
    fi
done

if [[ -z "$Server_Process_Identifier" ]]; then
    # Resolve the Godot binary: $Godot, then $Godot_Bin, then $PATH, then prompt.
    Godot_Binary="${Godot:-${Godot_Bin:-}}"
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

    echo "Dedicated server started on: $Endpoint"
    echo "Using: $Godot_Binary --headless --path . res://Scenes/Server.tscn -- ${Args[*]}"
    "$Godot_Binary" --headless --path . res://Scenes/Server.tscn -- "${Args[@]}" &
    Server_Process_Identifier=$!
fi

echo "Server console ready. Type commands or messages:"
rm -f server_command.txt
while kill -0 "$Server_Process_Identifier" 2>/dev/null; do
    if read -r Line; then
        if [[ -n "$Line" ]]; then
            echo "$Line" >> server_command.txt
        fi
    else
        sleep 0.1
    fi
done
wait "$Server_Process_Identifier"
