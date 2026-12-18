#!/usr/bin/env bash
# Creates the one-time USB RPPairing file and copies it into the GPSChanger app installed by Xcode.
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEVICE_TOOL="$ROOT/Kit/Mac/tools/idevice-tools"
LIST_TOOL="$ROOT/Kit/Mac/tools/idevice_id"

if [ ! -x "$DEVICE_TOOL" ] || [ ! -x "$LIST_TOOL" ]; then
    echo "[STOP] Missing idevice-tools or idevice_id in Kit/Mac/tools/" >&2
    exit 1
fi

UDIDS=()
while IFS= read -r line; do
    [ -n "$line" ] && UDIDS+=("$line")
done < <("$LIST_TOOL" 2>&1 </dev/null | awk '
    /connection_type:/ { is_usb = ($0 ~ /connection_type: Usb/) }
    is_usb && /udid: "/ {
        if (match($0, /udid: "[^"]+"/)) {
            u = substr($0, RSTART + 7, RLENGTH - 8)
            if (!seen[u]++) print u
        }
    }
')

if [ "${#UDIDS[@]}" -eq 0 ]; then
    echo "[STOP] No iPhone found on USB. Connect, unlock, and tap Trust." >&2
    exit 1
elif [ "${#UDIDS[@]}" -gt 1 ]; then
    echo "[STOP] More than one iPhone connected. Leave only one connected." >&2
    exit 1
fi

UDID="${UDIDS[0]}"
echo "[OK]   iPhone connected ($UDID)"

APP_ID="$("$DEVICE_TOOL" --udid "$UDID" instproxy lookup </dev/null 2>&1 | awk 'tolower($0) ~ /gpschanger/ { gsub(/^[[:space:]]+|[[:space:]]+$/, ""); print; exit }')"
if [ -z "$APP_ID" ]; then
    echo "[STOP] GPSChanger is not installed yet. Run it from Xcode (Cmd+R) first." >&2
    exit 1
fi
echo "[OK]   Found installed app ($APP_ID)"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/gpschanger-pair-XXXXXX")"
TMP_FILE="$TMP_DIR/rppairing.plist"
trap 'rm -rf "$TMP_DIR"' EXIT

PAIR_OUT="$("$DEVICE_TOOL" --udid "$UDID" remotepairing_lockdown pair gpschanger "$TMP_FILE" </dev/null 2>&1 || true)"
if [ ! -s "$TMP_FILE" ]; then
    echo "[STOP] Pairing failed. Unlock the iPhone and verify Developer Mode is on." >&2
    echo "$PAIR_OUT" >&2
    exit 1
fi
echo "[OK]   Pairing file created"

COPY_OUT="$("$DEVICE_TOOL" --udid "$UDID" afc --documents "$APP_ID" upload "$TMP_FILE" /Documents/rppairing.plist </dev/null 2>&1 || true)"
LISTING="$("$DEVICE_TOOL" --udid "$UDID" afc --documents "$APP_ID" list /Documents </dev/null 2>&1 || true)"
if ! printf '%s\n' "$LISTING" | grep -q "rppairing\.plist"; then
    echo "[STOP] Could not copy rppairing.plist into the app. Close GPSChanger on the iPhone and retry." >&2
    echo "$COPY_OUT" >&2
    exit 1
fi
echo "[OK]   Pairing file copied into the app"
echo ""
echo "Done! Next on iPhone: enable Wi-Fi, install Clash Mi, import Kit/loopback.yaml, turn on VPN, and tap Check now in GPSChanger."
