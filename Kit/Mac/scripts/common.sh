# Shared helpers for the .command files. Works with the bash 3.2 that comes with macOS.
Root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
DeviceTool="$Root/tools/idevice-tools"
ListTool="$Root/tools/idevice_id"
SignTool="$Root/tools/plumesign"
Ipa="$(dirname "$Root")/GPSChanger.ipa"

ok() { printf '\033[32m[OK]   %s\033[0m\n' "$1"; }
finished() { printf '\n\033[32m%s\033[0m\n' "$1"; }

# Shows one clear fix and ends the script: stop "problem" "fix line"...
stop() {
    printf '\n\033[31m[STOP] %s\033[0m\n' "$1"
    shift
    printf '\033[33m       %s\033[0m\n' "$@"
    exit 1
}

check_files() {
    local path
    for path in "$DeviceTool" "$ListTool" "$SignTool" "$Ipa"; do
        [ -f "$path" ] || stop "Missing file: $path" \
            "Keep the Mac folder inside the GPSChanger folder." \
            "If it is still missing, download and open the zip again."
    done
    # macOS marks downloaded files and would block each tool. Clears the mark in this Mac folder only.
    xattr -dr com.apple.quarantine "$Root" 2>/dev/null
    chmod +x "$Root"/*.command "$Root"/tools/*
}

# Sets Udid to the one iPhone connected by cable, or stops with a fix.
find_iphone() {
    Udid=$("$ListTool" 2>&1 | awk '
        /connection_type:/ { usb = ($0 ~ /connection_type: Usb/) }
        usb && match($0, /udid: "[^"]+"/) { print substr($0, RSTART + 7, RLENGTH - 8) }' | sort -u)
    [ -n "$Udid" ] || stop "No iPhone found on the USB cable." \
        "1. Connect the iPhone with a cable and unlock it." \
        "2. If the Mac asks to allow the accessory or to install an update for the iPhone, accept." \
        "3. Tap Trust on the iPhone and enter its passcode." \
        "4. Run this file again."
    [ "$(printf '%s\n' "$Udid" | wc -l)" -eq 1 ] || stop "More than one iPhone or iPad is connected." \
        "Leave only one connected and run this file again."
    ok "iPhone connected"
}

# plumesign's --udid option really wants the connection number, which changes each time the cable is plugged in.
connection_number() {
    "$ListTool" 2>&1 | awk -v udid="\"$Udid\"" '
        /connection_type:/ { usb = ($0 ~ /connection_type: Usb/) }
        /udid:/ { same = index($0, udid) }
        usb && same && /device_id:/ { gsub(/[^0-9]/, ""); print; exit }'
}

# Signing with a free Apple ID can change the app's ID, so look up the installed one.
installed_app_id() {
    "$DeviceTool" --udid "$Udid" instproxy lookup 2>&1 |
        grep -Ei '^[[:space:]]*[^[:space:]]*gpschanger[^[:space:]]*[[:space:]]*$' | head -n 1 | tr -d '[:space:]'
}
