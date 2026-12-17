#!/bin/bash
# Runs the Mac kit with stand-in tools and a pretend iPhone, so no device or Apple ID is needed.
Kit=$(cd "$(dirname "$0")/../Kit" && pwd)
Temp=$(mktemp -d); trap 'rm -rf "$Temp"' EXIT
export TMPDIR="$Temp/tmp dir"; mkdir "$TMPDIR"
K="$Temp/My Kit/Mac"; mkdir -p "$K/tools"
cp -R "$Kit/Mac/." "$K/"; touch "$K/../GPSChanger.ipa"
export S="$Temp/state"; Failures=0

cat > "$K/tools/idevice_id" <<'T'
#!/bin/bash
# The same iPhone can be listed twice: over Wi-Fi and over the cable.
printf 'UsbmuxdDevice {\n  connection_type: Network(1.2.3.4),\n  udid: "0000-AAA",\n  device_id: 7,\n}\n'
[ -f "$S/phone" ] && printf 'UsbmuxdDevice {\n  connection_type: Usb,\n  udid: "0000-AAA",\n  device_id: 12,\n}\n'
[ -f "$S/second" ] && printf 'UsbmuxdDevice {\n  connection_type: Usb,\n  udid: "0000-BBB",\n  device_id: 13,\n}\n'
printf 'UsbmuxdDevice {\n  connection_type: Network(1.2.3.4),\n  udid: "0000-WIFI",\n  device_id: 14,\n}\n'
T
cat > "$K/tools/idevice-tools" <<'T'
#!/bin/bash
[ "$1 $2" = "--udid 0000-AAA" ] || exit 9
shift 2
case "$*" in
    "amfi status") [ -f "$S/devmode" ] && echo "Enabled: true" || echo "Enabled: false" ;;
    "instproxy lookup") echo "com.apple.Maps"; [ -f "$S/app" ] && echo "  com.gpschanger.app.TEAM1  " ;;
    "remotepairing_lockdown pair gpschanger "*) [ -f "$S/nopair" ] || echo key > "$4" ;;
    "afc --documents com.gpschanger.app.TEAM1 upload "*" /Documents/rppairing.plist") [ -f "$5" ] && touch "$S/copied" ;;
    "afc --documents com.gpschanger.app.TEAM1 list /Documents") [ -f "$S/copied" ] && echo "rppairing.plist" ;;
esac
exit 0
T
cat > "$K/tools/plumesign" <<'T'
#!/bin/bash
echo "$1 $2" >> "$S/calls"
case "$1 $2" in
    "account list") [ -f "$S/account" ] && echo "Saved accounts:" >&2 || echo "No accounts found" >&2 ;;
    "account login") [ "$3 $4" = "--username me@example.com" ] || exit 2
        touch "$S/account"; rm -f "$S/expired" ;;
    "sign --package") [ -f "$3" ] && [ "$7" = "12" ] && [ ! -f "$S/expired" ] && [ ! -f "$S/limit" ] && touch "$S/app" ;;
esac
T
chmod +x "$K"/tools/*

Email="me@example.com"; Retry=$'y\nme@example.com'

# expect "name" "state files" "answer" exit-code "text in the output" file [arguments]
expect() {
    local name=$1 state=$2 answer=$3 code=$4 text=$5 output got f; shift 5
    rm -rf "$S"; mkdir "$S"; for f in $state; do touch "$S/$f"; done
    output=$(cd / && printf '%s\n' "$answer" | /bin/bash "$K/$@" 2>&1); got=$?
    if [ $got -eq "$code" ] && [[ "$output" == *"$text"* ]] && [ -z "$(ls -A "$TMPDIR")" ]; then echo "PASS  $name"
    else echo "FAIL  $name (exit $got)"; echo "$output"; Failures=$((Failures + 1)); fi
}
expect "no iPhone"             ""                      ""  1 "No iPhone found"          1-Check-Mac-and-iPhone.command
expect "two iPhones"           "phone second"          ""  1 "More than one"            1-Check-Mac-and-iPhone.command
expect "Developer Mode off"    "phone"                 ""  1 "Developer Mode is off"    1-Check-Mac-and-iPhone.command
expect "all ready"             "phone devmode"         ""  0 "All good"                 1-Check-Mac-and-iPhone.command
expect "first install"         "phone"                 "$Email" 0 "Then run 3-Pair"    2-Install-App.command
expect "no email typed"        "phone"                 ""  1 "not an email address"     2-Install-App.command
expect "bad email typed"       "phone"                 "me" 1 "not an email address"    2-Install-App.command
expect "weekly refresh"        "phone account app"     ""  0 "Run this again within"    Refresh.command
expect "expired, retry"        "phone account expired" "$Retry" 0 "Run this again within"    Refresh.command
expect "expired, no retry"     "phone account expired" "n" 1 "was not installed"        Refresh.command
expect "app limit"             "phone account limit"   "$Retry" 1 "was not installed"        2-Install-App.command
expect "pair without the app"  "phone"                 ""  1 "is not installed"         3-Pair-iPhone.command
expect "pairing refused"       "phone app nopair"      ""  1 "Pairing failed"           3-Pair-iPhone.command
expect "pair"                  "phone app"             ""  0 "copied into the app"      3-Pair-iPhone.command
rm "$K/../GPSChanger.ipa"
expect "missing app file"      "phone"                 ""  1 "Missing file"             2-Install-App.command
exit $Failures
