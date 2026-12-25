#!/bin/sh
# Replaces the bundled core with the latest Concord release, and puts the old one back if it fails.

. "$IPKG_INSTROOT/etc/nikki/scripts/include.sh"

RELEASE_API="https://api.github.com/repos/concord-net/concord/releases/latest"
STABLE_SECONDS=10
START_TIMEOUT=60

report() {
	write_update_status core "$1" "$2"
	log "Core" "Update: $1${2:+ ($2)}."
}

cleanup() {
	rm -f "$CORE_PATH.new" "$release_file"
}

fail() {
	cleanup
	report failed "$1"
	exit 1
}

release_field() {
	yq -p json -r "$1" "$release_file" 2> /dev/null
}

service_running() {
	[ "$(ubus call service list '{"name":"nikki"}' | jsonfilter -q -e '@.nikki.instances.nikki.running')" = "true" ]
}

api_answers() {
	local listen secret
	listen=$(yq -M -r '.external-controller // ""' "$RUN_PROFILE_PATH")
	secret=$(yq -M -r '.secret // ""' "$RUN_PROFILE_PATH")
	[ -z "$listen" ] || curl -s -f -m 3 --oauth2-bearer "$secret" "http://127.0.0.1:${listen##*:}/version" > /dev/null
}

core_is_stable() {
	local pid last_pid="" stable=0 waited=0
	while [ "$waited" -lt "$START_TIMEOUT" ]; do
		pid=$(cat "$PID_FILE_PATH" 2> /dev/null)
		if [ -n "$pid" ] && [ "$pid" = "$last_pid" ] && [ "$(readlink "/proc/$pid/exe")" = "$CORE_PATH" ]; then
			stable=$((stable + 1))
		else
			stable=0
		fi
		[ "$stable" -ge "$STABLE_SECONDS" ] && api_answers && return 0
		last_pid="$pid"
		waited=$((waited + 1))
		sleep 1
	done
	return 1
}

restore_old_core() {
	mv -f "$CORE_PATH.old" "$CORE_PATH"
	/etc/init.d/nikki restart > /dev/null 2>&1
}

prepare_files
release_file="$TEMP_DIR/concord-release.json"

exec 9> "$TEMP_DIR/update-core.lock"
flock -n 9 || exit 0

current=$(cat "$CORE_VERSION_PATH" 2> /dev/null)
report checking
error=$(curl -sS -f -L -m 60 --connect-timeout 15 --retry 2 -o "$release_file" "$RELEASE_API" 2>&1) || fail "Could not reach the GitHub API: $error"

tag=$(release_field '.tag_name // ""')
latest=$(echo "${tag#v}" | tr '+' '.')
asset="-$(uname -m)-unknown-linux-musl"
url=$(release_field ".assets[] | select(.name | test(\"$asset\$\")) | .browser_download_url")
sha256=$(release_field ".assets[] | select(.name | test(\"$asset\$\")) | .digest" | sed 's/^sha256://')
[ -n "$latest" ] && [ -n "$url" ] && [ "${#sha256}" = 64 ] || fail "The latest Concord release has no build for $(uname -m)"

if [ "$latest" = "$current" ]; then
	cleanup
	report latest "$current"
	exit 0
fi

report downloading "$latest"
error=$(curl -sS -f -L -m 1200 --connect-timeout 15 --speed-limit 1024 --speed-time 60 -o "$CORE_PATH.new" "$url" 2>&1) || fail "Download failed: $error"
echo "$sha256  $CORE_PATH.new" | sha256sum -c - > /dev/null 2>&1 || fail "Checksum mismatch"
chmod 755 "$CORE_PATH.new"

report testing "$latest"
"$CORE_PATH.new" --version > /dev/null 2>&1 || fail "The new core does not run on this device"
if [ -f "$RUN_PROFILE_PATH" ]; then
	"$CORE_PATH.new" -t -c "$RUN_PROFILE_PATH" >> "$CORE_LOG_PATH" 2>&1 || fail "The new core rejects the current profile"
fi

was_running=0
service_running && was_running=1
mv -f "$CORE_PATH" "$CORE_PATH.old" || fail "Could not replace the core"
if ! mv -f "$CORE_PATH.new" "$CORE_PATH"; then
	mv -f "$CORE_PATH.old" "$CORE_PATH"
	fail "Could not replace the core"
fi

if [ "$was_running" = 1 ]; then
	report restarting "$latest"
	/etc/init.d/nikki restart > /dev/null 2>&1
	if ! core_is_stable; then
		restore_old_core
		fail "$latest did not stay up, went back to $current"
	fi
fi

echo "$latest" > "$CORE_VERSION_PATH"
rm -f "$CORE_PATH.old"
cleanup
report "done" "$latest"
