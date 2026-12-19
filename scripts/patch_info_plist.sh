#!/usr/bin/env bash
set -euo pipefail

# Usage:
#   ./scripts/patch_info_plist.sh /path/to/Messenger.app/Info.plist
#   ./scripts/patch_info_plist.sh /path/to/Messenger.ipa

TARGET="${1:-}"
KEY="NSSpeechRecognitionUsageDescription"
DESC="MessengerVoiceVI sử dụng nhận dạng giọng nói để chuyển lời nói tiếng Việt/Anh thành văn bản."

if [[ -z "$TARGET" || ! -e "$TARGET" ]]; then
    echo "Usage: $0 <Messenger.app/Info.plist | Messenger.ipa>"
    exit 1
fi

patch_plist() {
    local plist="$1"
    if command -v plutil >/dev/null 2>&1 && plutil -help 2>&1 | grep -q -- "-replace"; then
        plutil -replace "$KEY" -string "$DESC" "$plist"
    elif command -v /usr/libexec/PlistBuddy >/dev/null 2>&1; then
        /usr/libexec/PlistBuddy -c "Delete :$KEY" "$plist" >/dev/null 2>&1 || true
        /usr/libexec/PlistBuddy -c "Add :$KEY string $DESC" "$plist"
    else
        python3 - "$plist" "$KEY" "$DESC" <<'PY'
import plistlib, sys
p, k, v = sys.argv[1], sys.argv[2], sys.argv[3]
with open(p, "rb") as f:
    data = plistlib.load(f)
data[k] = v
with open(p, "wb") as f:
    plistlib.dump(data, f)
PY
    fi
    echo "[+] Patched $KEY into $plist"
}

if [[ "$TARGET" == *.ipa ]]; then
    WORK="$(mktemp -d)"
    trap 'rm -rf "$WORK"' EXIT
    unzip -q "$TARGET" -d "$WORK"
    PLIST="$(find "$WORK/Payload" -maxdepth 2 -name "Info.plist" | head -n 1)"
    if [[ -z "$PLIST" ]]; then
        echo "[-] Info.plist not found inside IPA"
        exit 1
    fi
    patch_plist "$PLIST"
    OUT="${TARGET%.ipa}_patched.ipa"
    (cd "$WORK" && zip -qr "$OUT" Payload)
    echo "[+] Output IPA: $OUT"
else
    patch_plist "$TARGET"
fi
