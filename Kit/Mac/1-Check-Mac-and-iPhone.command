#!/bin/bash
# Step 1: checks the files, the cable and Developer Mode. Changes nothing on the iPhone except showing the Developer Mode switch.
. "$(dirname "$0")/scripts/common.sh"

printf 'Step 1 of 3: checking this Mac and the iPhone\n\n'
check_files
ok "All files are here"
find_iphone

Status=$("$DeviceTool" --udid "$Udid" amfi status 2>&1)
case "$Status" in
    *"Enabled: true"*)
        ok "Developer Mode is on"
        finished "All good. Now run 2-Install-App"
        exit 0 ;;
    *"Enabled: false"*) ;;
    *) stop "The iPhone did not answer." "Unlock it, tap Trust if it asks, and run this file again." "" "$Status" ;;
esac

# Makes the Developer Mode switch appear in Settings.
"$DeviceTool" --udid "$Udid" amfi show >/dev/null 2>&1
stop "Developer Mode is off." \
    "On the iPhone:" \
    "1. Open Settings > Privacy & Security > Developer Mode (at the bottom)." \
    "2. Turn it on and tap Restart." \
    "3. After the restart, unlock the iPhone, tap Turn On and enter the passcode." \
    "4. Run this file again."
