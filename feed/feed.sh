#!/bin/sh
# Adds the signed sonikki feed to apk or opkg.

repository_url="${REPOSITORY_URL:-https://seiry.github.io/OpenWrt-sonikki}"

. /etc/openwrt_release

case "$DISTRIB_RELEASE" in
	*24.10*) branch="openwrt-24.10" ;;
	*25.12* | SNAPSHOT) branch="openwrt-25.12" ;;
	*)
		echo "unsupported release: $DISTRIB_RELEASE"
		exit 1
		;;
esac

case "$DISTRIB_ARCH" in
	aarch64_cortex-a53 | aarch64_cortex-a72 | aarch64_cortex-a76 | aarch64_generic | x86_64) ;;
	*)
		echo "unsupported architecture: $DISTRIB_ARCH (Concord has no build for it)"
		exit 1
		;;
esac

if [ ! -x /sbin/fw4 ]; then
	echo "firewall4 is required"
	exit 1
fi

feed_url="$repository_url/$branch/$DISTRIB_ARCH/sonikki"

if [ -x /usr/bin/apk ]; then
	list=/etc/apk/repositories.d/customfeeds.list
	wget -q -O /etc/apk/keys/sonikki.pem "$repository_url/public-key.pem" || exit 1
	touch "$list"
	sed -i '\#/sonikki/packages.adb$#d' "$list"
	echo "$feed_url/packages.adb" >> "$list"
	apk update
else
	list=/etc/opkg/customfeeds.conf
	wget -q -O /tmp/sonikki.pub "$repository_url/key-build.pub" || exit 1
	opkg-key add /tmp/sonikki.pub
	rm -f /tmp/sonikki.pub
	sed -i '/^src\/gz sonikki /d' "$list"
	echo "src/gz sonikki $feed_url" >> "$list"
	opkg update
fi
