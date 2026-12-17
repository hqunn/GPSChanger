#!/bin/bash
# Step 2, and the weekly Refresh: signs the app with the tester's own Apple ID and installs it.
# Installing over the old app keeps its pairing file and favorites. Never delete the app first.
. "$(dirname "$0")/scripts/common.sh"

# plumesign logs debug details by default; show only its normal messages.
export RUST_LOG=info

sign_in() {
    printf '\nSign in with your own Apple ID. It goes to Apple, not to the person who made this app.\n'
    printf 'The password is visible while you type it, so make sure nobody is watching.\n\n'
    # Without an email on the command line, plumesign only prints its help.
    local email
    read -r -p "Apple ID email: " email
    [[ "$email" =~ ^[^[:space:]@]+@[^[:space:]@]+$ ]] ||
        stop "That is not an email address." "Run this file again and type your full Apple ID email."
    "$SignTool" account login --username "$email"
}

install_app() {
    printf '\nSigning and installing. Keep the iPhone unlocked...\n\n'
    local number
    number=$(connection_number)
    [ -n "$number" ] || stop "The iPhone was disconnected." "Connect it again, unlock it, and run this file again."
    "$SignTool" sign --package "$Ipa" --apple-id --register-and-install --udid "$number"
}

if [ "$1" = "--refresh" ]; then printf 'Weekly refresh: renewing GPSChanger for 7 more days\n\n'
else printf 'Step 2 of 3: installing GPSChanger\n\n'; fi

check_files
find_iphone

# plumesign saves the sign-in on this Mac, so this is normally needed only once.
case "$("$SignTool" account list 2>&1)" in
    *"Saved accounts"*) ;;
    *)  sign_in || stop "The sign-in did not work." "Check the email, password and 6-digit code, then run this file again."
        ok "Signed in" ;;
esac

install_app
Result=$?
if [ $Result -ne 0 ]; then
    printf '\n\033[33mThat did not work. Apple sometimes asks you to sign in again.\033[0m\n'
    read -r -p "Sign in again and retry? (Y/N): " Answer
    case "$Answer" in [Yy]*) sign_in && install_app; Result=$? ;; esac
fi
if [ $Result -ne 0 ] || [ -z "$(installed_app_id)" ]; then
    stop "The app was not installed." \
        "Read the message above. Common causes:" \
        "- The iPhone was locked, or Developer Mode is off: run 1-Check-Mac-and-iPhone." \
        "- This iPhone already has 3 apps signed with a free Apple ID: delete one of the others." \
        "Then run this file again."
fi
ok "Installed"

if [ "$1" = "--refresh" ]; then
    finished "Done. Open GPSChanger once to check it. Run this again within 7 days."
    exit 0
fi
finished "On the iPhone:"
echo "1. Open Settings > General > VPN & Device Management."
echo "2. Tap your Apple ID and tap Trust."
echo "Then run 3-Pair-iPhone"
