#!/bin/sh
# Installs sonikki from its feed. An installed Nikki is replaced and its configuration is kept.

export REPOSITORY_URL="${REPOSITORY_URL:-https://seiry.github.io/OpenWrt-sonikki}"
download_dir=/tmp/sonikki-install

wget -q -O /tmp/sonikki-feed.sh "$REPOSITORY_URL/feed.sh" && sh /tmp/sonikki-feed.sh || exit 1
rm -f /tmp/sonikki-feed.sh

if [ -x /usr/bin/apk ]; then
	installed() { apk list --installed --manifest "$1" 2> /dev/null | cut -d ' ' -f 1; }
else
	installed() { opkg list-installed "$1" | cut -d ' ' -f 1; }
fi

packages="sonikki luci-app-sonikki"
for language in $(installed 'luci-i18n-base-*' | cut -d '-' -f 4-); do
	case "$language" in
		es | ru | zh-cn | zh-tw) packages="$packages luci-i18n-sonikki-$language" ;;
	esac
done

# Nikki's removal takes the proxy down, so everything is downloaded before it.
replaced="$(installed 'luci-i18n-nikki-*') $(installed luci-app-nikki) $(installed nikki) $(installed mihomo-meta) $(installed mihomo-alpha)"
if [ -z "$(echo $replaced)" ]; then
	if [ -x /usr/bin/apk ]; then apk add $packages; else opkg install $packages; fi
	exit
fi

echo "replacing:" $replaced
was_enabled=0
/etc/init.d/nikki enabled && was_enabled=1
rm -rf "$download_dir"
mkdir -p "$download_dir"
cd "$download_dir" || exit 1
cp /etc/config/nikki "$download_dir/nikki.conf"

if [ -x /usr/bin/apk ]; then
	apk add unzip libstdcpp libgcc && apk fetch $packages || exit 1
	# Kernel modules built into a custom firmware cannot be downloaded again once they are removed.
	orphans="$(apk del --simulate $replaced | sed -n 's/^.* Purging \([^ ]*\) .*$/\1/p' | grep -vE '^(nikki|luci-(app|i18n)-nikki.*|mihomo-.*)$')"
	[ -z "$orphans" ] || apk add $orphans || exit 1
	apk del $replaced
	apk add --allow-untrusted ./*.apk && apk add $packages && { [ -z "$orphans" ] || apk del $orphans; }
else
	opkg install unzip libstdcpp libgcc && opkg download $packages || exit 1
	opkg remove $replaced
	opkg install ./*.ipk
fi || exit 1

cp "$download_dir/nikki.conf" /etc/config/nikki
[ "$was_enabled" = 1 ] && /etc/init.d/nikki enable
/etc/init.d/nikki restart
cd / && rm -rf "$download_dir"
