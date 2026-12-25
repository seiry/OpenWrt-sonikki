#!/usr/bin/env bash
# Replaces a configured Nikki with sonikki on a real OpenWrt userland, sends LAN traffic through
# it, then updates the core and the dashboard, including releases that must be refused or undone.
# Usage: test/e2e.sh <openwrt rootfs image> <feed directory>
set -euo pipefail

image=$1
feed=$(realpath "$2")
here=$(realpath "$(dirname "$0")")
work=$(mktemp -d)
wan_gateway=172.30.0.1
router_wan=172.30.0.2
router_lan=172.31.0.2
client_lan=172.31.0.3
mirror=http://$wan_gateway:8000
mainland_ip=223.5.5.5
overseas_ip_nikki_lists_as_mainland=43.168.117.43

r() { docker exec router "$@"; }
rsh() { docker exec router sh -c "$1"; }
client() { docker exec client sh -c "$1"; }
api() { rsh "curl -s -f -m 5 -H 'Authorization: Bearer e2e' http://127.0.0.1:9090$1"; }
ok() { echo "ok: $*"; }
die() { echo "FAILED: $*"; exit 1; }

wait_for() {
	local seconds=$1 what=$2
	shift 2
	for _ in $(seq "$seconds"); do
		if "$@" > /dev/null 2>&1; then return 0; fi
		sleep 1
	done
	die "timed out waiting for $what"
}

finish() {
	local result=$?
	if [ "$result" != 0 ]; then
		echo "::group::router state"
		rsh 'cat /var/log/nikki/app.log; echo ---; tail -n 60 /var/log/nikki/core.log; echo ---; logread | tail -n 60; echo ---; nft list table inet nikki | grep -vE "^\s+([0-9a-f.:/]+(, )?)+,?$" | tail -n 80; ip addr; ip rule; ip route; for dns in 1.1.1.1 8.8.8.8; do nslookup downloads.openwrt.org $dns; done' || true
		cat "$work/github.log" || true
		echo "::endgroup::"
	fi
	docker rm -f router client > /dev/null 2>&1 || true
	docker network rm e2e-wan e2e-lan > /dev/null 2>&1 || true
	sudo pkill -f "$here/github.py" || true
	kill "${feed_server:-}" 2> /dev/null || true
	exit "$result"
}
trap finish EXIT

start_router() {
	sudo modprobe -a tun dummy nft_tproxy nft_socket nft_redir nft_masq nft_ct inet_diag 2> /dev/null || true
	docker network create --subnet 172.30.0.0/24 --gateway "$wan_gateway" e2e-wan > /dev/null
	docker network create --internal --subnet 172.31.0.0/24 --gateway 172.31.0.1 e2e-lan > /dev/null
	docker create --name router --privileged --device /dev/net/tun \
		--network "name=e2e-wan,ip=$router_wan,driver-opt=com.docker.network.endpoint.ifname=wan0" \
		--network "name=e2e-lan,ip=$router_lan,driver-opt=com.docker.network.endpoint.ifname=lan0" \
		--add-host "api.github.com:$wan_gateway" --add-host "core.example.com:$wan_gateway" \
		"$image" /sbin/init > /dev/null
	cat > "$work/network" <<- CONFIG
		config interface 'loopback'
			option device 'lo'
			option proto 'static'
			option ipaddr '127.0.0.1'
			option netmask '255.0.0.0'
		config interface 'wan'
			option device 'wan0'
			option proto 'static'
			option ipaddr '$router_wan'
			option netmask '255.255.255.0'
			option gateway '$wan_gateway'
			list dns '1.1.1.1'
			list dns '8.8.8.8'
		config interface 'lan'
			option device 'lan0'
			option proto 'static'
			option ipaddr '$router_lan'
			option netmask '255.255.255.0'
	CONFIG
	docker cp "$work/network" router:/etc/config/network
	docker start router > /dev/null
	wait_for 60 "the router to reach the feed" r wget -q -O /dev/null "$mirror/feed.sh"
	wait_for 30 "the router to resolve names" r nslookup downloads.openwrt.org 127.0.0.1

	docker run -d --name client --cap-add NET_ADMIN --network e2e-lan --ip "$client_lan" \
		alpine:3 sleep infinity > /dev/null
	docker exec client sh -c "ip route replace default via $router_lan; echo nameserver $router_lan > /etc/resolv.conf"
}

serve_feed() {
	cp "$here"/../feed/* "$feed/"
	python3 -m http.server 8000 --directory "$feed" > "$work/feed.log" 2>&1 &
	feed_server=$!
}

serve_github() {
	mkdir -p "$work/releases"
	openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=e2e-github \
		-addext "subjectAltName=DNS:api.github.com,DNS:core.example.com" \
		-keyout "$work/tls.key" -out "$work/tls.crt" 2> /dev/null
	sudo python3 "$here/github.py" "$wan_gateway" "$work/releases" "$work/tls.crt" "$work/tls.key" > "$work/github.log" 2>&1 &
	wait_for 10 "the stand-in GitHub" grep serving "$work/github.log"
	docker exec -i router sh -c 'cat >> /etc/ssl/certs/ca-certificates.crt' < "$work/tls.crt"
}

release_core() {
	local tag=$1 file=$2 sha256=${3:-}
	[ -n "$sha256" ] || sha256=$(sha256sum "$work/releases/$file" | cut -d ' ' -f 1)
	cat > "$work/releases/latest.json" <<- JSON
		{ "tag_name": "$tag", "assets": [ {
			"name": "concord-${tag/+/.}-$(uname -m)-unknown-linux-musl",
			"browser_download_url": "https://core.example.com/asset/$file",
			"digest": "sha256:$sha256" } ] }
	JSON
}

core_hash() { rsh 'sha256sum /usr/libexec/sonikki/concord' | cut -d ' ' -f 1; }
core_pid() { rsh 'pidof concord' | tr -d '\r\n'; }

run_update() {
	r ubus call luci.nikki update "{\"target\":\"$1\"}" > /dev/null
	wait_for 150 "the $1 update to end" update_ended "$1"
	r ubus call luci.nikki update_status "{\"target\":\"$1\"}" | tr -d '\n\t' | tee /dev/stderr
	echo
}
update_ended() { r ubus call luci.nikki update_status "{\"target\":\"$1\"}" | grep -E '"(done|latest|failed)"' > /dev/null; }

install_configured_nikki() {
	wait_for 60 "the original Nikki's feed script" r wget -O /tmp/nikki-feed.sh https://raw.githubusercontent.com/nikkinikki-org/OpenWrt-nikki/refs/heads/main/feed.sh
	rsh 'ash /tmp/nikki-feed.sh && if [ -x /usr/bin/apk ]; then apk add mihomo-meta nikki luci-app-nikki luci-i18n-nikki-zh-cn luci-i18n-base-zh-cn; else opkg install mihomo-meta nikki luci-app-nikki luci-i18n-nikki-zh-cn luci-i18n-base-zh-cn; fi' > "$work/nikki.log" 2>&1 \
		|| { tail -n 40 "$work/nikki.log"; die "could not install the original Nikki"; }

	local private public
	private=$(openssl ecparam -name prime256v1 -genkey -noout -outform DER | base64 -w 0)
	public=$(openssl ecparam -name prime256v1 -genkey -noout | openssl ec -pubout -outform DER 2> /dev/null | base64 -w 0)
	sed -e "s#@PRIVATE_KEY_1@#${private:0:64}#" -e "s#@PRIVATE_KEY_2@#${private:64}#" \
		-e "s#@PUBLIC_KEY_1@#${public:0:64}#" -e "s#@PUBLIC_KEY_2@#${public:64}#" \
		"$here/profile.yaml" > "$work/profile.yaml"
	docker cp "$work/profile.yaml" router:/etc/nikki/profiles/e2e.yaml
	rsh "uci batch <<-BATCH
		set nikki.config.enabled=1
		set nikki.config.profile=file:e2e.yaml
		set nikki.config.scheduled_restart_cron='7 7 * * *'
		set nikki.mixin.log_level=info
		set nikki.mixin.api_secret=e2e
		set nikki.mixin.dns_mode=redir-host
		set nikki.proxy.router_proxy=0
		set nikki.proxy.bypass_china_mainland_ip=1
		set nikki.proxy.bypass_china_mainland_ip6=1
		commit nikki
	BATCH
	/etc/init.d/nikki enable"
}

test_replaces_nikki() {
	install_configured_nikki
	rsh "wget -q -O /tmp/install.sh $mirror/install.sh && REPOSITORY_URL=$mirror sh /tmp/install.sh" > "$work/install.log" 2>&1 \
		|| { tail -n 60 "$work/install.log"; die "install.sh failed"; }
	if grep -E 'Purging kmod-' "$work/install.log"; then die "replacing Nikki removed kernel modules"; fi
	local installed
	installed=$(rsh 'if [ -x /usr/bin/apk ]; then apk list -I --manifest; else opkg list-installed; fi')
	for package in sonikki luci-app-sonikki luci-i18n-sonikki-zh-cn; do
		grep -qE "^$package " <<< "$installed" || { tail -n 60 "$work/install.log"; die "$package is not installed"; }
	done
	if grep -E '^(nikki|luci-app-nikki|luci-i18n-nikki.*|mihomo.*) ' <<< "$installed"; then die "Nikki packages are left"; fi
	[ "$(r uci get nikki.config.scheduled_restart_cron)" = "7 7 * * *" ] || die "the Nikki configuration was lost"
	r test -f /etc/nikki/profiles/e2e.yaml || die "the Nikki profile was lost"
	rsh '/etc/init.d/nikki enabled' || die "the service is not enabled after the switch"
	[ "$(r uci get firewall.nikki.path)" = /etc/nikki/scripts/firewall_include.sh ] || die "the firewall include is gone"
	ok "install.sh replaced Nikki and kept its configuration"
}

test_service_comes_up() {
	wait_for 60 "the core API" api /version
	wait_for 40 "the nikki nft table" r nft list table inet nikki
	r ip link show nikki > /dev/null || die "no TUN device"
	api /proxies | grep masque-with-wrapped-keys > /dev/null || die "the masque proxy was dropped because of its wrapped keys"
	r ubus call luci.nikki version | tr -d '\n' | grep -E '"core": "[0-9.]+"' || die "LuCI shows no core version"
	wait_for 60 "the first dashboard download" r test -s /etc/nikki/run/ui/index.html
	rsh 'curl -s -f http://127.0.0.1:9090/ui/ | grep -qi "<html"' || die "the dashboard is not served"
	ok "Concord runs with the Nikki profile, the wrapped masque keys and the dashboard"
}

test_lan_traffic() {
	client 'wget -q -T 20 -O /dev/null http://www.gstatic.com/generate_204' || die "a LAN client has no internet through the core"
	client "nc -w 3 $overseas_ip_nikki_lists_as_mainland 8443 < /dev/null; nc -w 3 $mainland_ip 8443 < /dev/null; echo x | nc -u -w 2 9.9.9.9 8443; true"
	sleep 2
	local log
	log=$(r cat /var/log/nikki/core.log)
	grep -qE 'gstatic|:80' <<< "$log" || die "the LAN TCP connection did not reach the core"
	grep -qF "$overseas_ip_nikki_lists_as_mainland:8443" <<< "$log" || die "an overseas address still bypasses the core"
	grep -qF "9.9.9.9:8443" <<< "$log" || die "LAN UDP did not reach the core"
	if grep -F "$mainland_ip:8443" <<< "$log"; then die "a mainland address did not bypass the core"; fi
	ok "LAN TCP, UDP and DNS go through the core, only mainland addresses bypass it"
}

test_core_update() {
	local bundled before
	bundled=$(core_hash)
	docker cp router:/usr/libexec/sonikki/concord "$work/releases/bundled" > /dev/null

	release_core "v$(r cat /usr/libexec/sonikki/version)" bundled
	run_update core | grep '"latest"' || die "the bundled version was not recognised as the latest"

	before=$(core_pid)
	(cat "$work/releases/bundled"; echo corrupt) > "$work/releases/corrupt"
	release_core v9.0.0+1 corrupt "$(printf '0%.0s' {1..64})"
	run_update core | grep '"failed".*Checksum' || die "a corrupt download was accepted"
	[ "$(core_hash)" = "$bundled" ] && [ "$(core_pid)" = "$before" ] || die "a refused update touched the running core"
	ok "a corrupt download is refused and the running core is left alone"

	printf '#!/bin/sh\ncase "$1" in --version | -t) exit 0 ;; esac\nsleep 2\nexit 1\n' > "$work/releases/crashing"
	release_core v9.0.0+2 crashing
	run_update core | grep '"failed".*went back' || die "a core that crashes was kept"
	[ "$(core_hash)" = "$bundled" ] || die "the old core was not restored"
	wait_for 60 "the restored core" api /version
	ok "a core that crashes after the switch is replaced by the old one"

	(cat "$work/releases/bundled"; echo newer) > "$work/releases/newer"
	release_core v9.0.0+3 newer
	run_update core | grep '"done"' || die "a good update failed"
	[ "$(core_hash)" = "$(sha256sum "$work/releases/newer" | cut -d ' ' -f 1)" ] || die "the new core is not in place"
	[ "$(r cat /usr/libexec/sonikki/version)" = 9.0.0.3 ] || die "the core version was not recorded"
	api /version > /dev/null || die "the updated core does not answer"
	wait_for 40 "the nikki nft table" r nft list table inet nikki
	client 'wget -q -T 20 -O /dev/null http://www.gstatic.com/generate_204' || die "no internet after the core update"
	[ -z "$(rsh 'ls /usr/libexec/sonikki | grep -vE "^(concord|version)$"')" ] || die "the update left files behind"
	ok "a new core is installed and used without touching the package"
}

test_dashboard_update() {
	rsh 'echo stale > /etc/nikki/run/ui/stale.txt'
	run_update dashboard | grep '"done"' || die "the dashboard update failed"
	r test -s /etc/nikki/run/ui/index.html || die "the dashboard is gone"
	if r test -e /etc/nikki/run/ui/stale.txt; then die "old dashboard files were kept"; fi
	rsh 'curl -s -f http://127.0.0.1:9090/ui/ | grep -qi "<html"' || die "the new dashboard is not served"
	ok "the dashboard button downloads and serves the dashboard"
}

test_stop_cleans_up() {
	r /etc/init.d/nikki stop
	if r nft list table inet nikki > /dev/null 2>&1; then die "the nft table outlived the service"; fi
	client 'wget -q -T 20 -O /dev/null http://www.gstatic.com/generate_204' || die "no direct internet after the service stopped"
	ok "stopping the service gives direct internet back"
}

serve_feed
start_router
test_replaces_nikki
serve_github
test_service_comes_up
test_lan_traffic
test_core_update
test_dashboard_update
test_stop_cleans_up
