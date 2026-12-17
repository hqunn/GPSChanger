#!/bin/bash
# Step 3: creates the pairing file over USB, copies it into the app and deletes it from this Mac.
. "$(dirname "$0")/scripts/common.sh"

printf 'Step 3 of 3: pairing the app with this iPhone\n\n'
check_files
find_iphone

AppId=$(installed_app_id)
[ -n "$AppId" ] || stop "GPSChanger is not installed." "Run 2-Install-App first."

# The file holds a private key to this iPhone, so it never stays on the Mac.
Folder=$(mktemp -d) || stop "Could not create a temporary folder." "Free some disk space and run this file again."
trap 'rm -rf "$Folder"' EXIT
trap 'exit 1' HUP INT TERM
File="$Folder/rppairing.plist"

# The name must match PairingStore.hostname in the app.
Pairing=$("$DeviceTool" --udid "$Udid" remotepairing_lockdown pair gpschanger "$File" 2>&1)
[ -f "$File" ] || stop "Pairing failed." \
    "Unlock the iPhone, check that Developer Mode is on, and run this file again." "" "$Pairing"
ok "Pairing file created"

Copy=$("$DeviceTool" --udid "$Udid" afc --documents "$AppId" upload "$File" /Documents/rppairing.plist 2>&1)
case "$("$DeviceTool" --udid "$Udid" afc --documents "$AppId" list /Documents 2>&1)" in
    *rppairing.plist*) ok "Pairing file copied into the app" ;;
    *) stop "Could not copy the pairing file into the app." "Close GPSChanger on the iPhone and run this file again." "" "$Copy" ;;
esac

finished "The Mac part is finished. Now on the iPhone:"
echo "1. Connect to Wi-Fi and open GPSChanger. The Setup screen opens."
echo "2. Tap Get Clash Mi and install it (skip 2-4 if you have LocalDevVPN; just turn it on)."
echo "3. Back in GPSChanger, tap Add the VPN profile, then save and select loopback.yaml in Clash Mi."
echo "4. Turn the VPN on in Clash Mi and tap Allow."
echo "5. In GPSChanger, tap Check now and wait for 5 green ticks."
