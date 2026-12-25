#!/bin/sh
# Concord serves external-ui but never downloads external-ui-url, so this does.

. "$IPKG_INSTROOT/etc/nikki/scripts/include.sh"

report() {
	write_update_status dashboard "$1" "$2"
	log "Dashboard" "Update: $1${2:+ ($2)}."
}

fail() {
	rm -rf "$work_dir"
	report failed "$1"
	exit 1
}

prepare_files
work_dir="$TEMP_DIR/dashboard"

exec 9> "$TEMP_DIR/update-dashboard.lock"
flock -n 9 || exit 0

url=$(yq -M -r '.external-ui-url // ""' "$RUN_PROFILE_PATH" 2> /dev/null)
ui_path=$(yq -M -r '[.external-ui // "", .external-ui-name // ""] | join("/")' "$RUN_PROFILE_PATH" 2> /dev/null)
case "$ui_path" in
	""|/*|*..*) fail "external-ui should be a directory inside $RUN_DIR" ;;
esac
[ -n "$url" ] || fail "external-ui-url is not set"
ui_dir="$RUN_DIR/${ui_path%/}"

report downloading
rm -rf "$work_dir"
mkdir -p "$work_dir/files" "$ui_dir"
error=$(curl -sS -f -L -m 600 --connect-timeout 15 --retry 2 -o "$work_dir/ui.zip" "$url" 2>&1) || fail "Download failed: $error"
unzip -q "$work_dir/ui.zip" -d "$work_dir/files" || fail "The download is not a zip archive"
rm -f "$work_dir/ui.zip"
index=$(find "$work_dir/files" -maxdepth 2 -name index.html | head -n 1)
[ -n "$index" ] || fail "The archive has no index.html"

find "$ui_dir" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
cp -R "$(dirname "$index")/." "$ui_dir/" || fail "Could not write $ui_dir"
rm -rf "$work_dir"
report "done"
