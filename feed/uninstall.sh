#!/bin/sh
# Removes sonikki, its configuration and its feed.

if [ -x /usr/bin/apk ]; then
	apk del $(apk list --installed --manifest 'luci-i18n-sonikki-*' | cut -d ' ' -f 1) luci-app-sonikki sonikki
	sed -i '\#/sonikki/packages.adb$#d' /etc/apk/repositories.d/customfeeds.list
	rm -f /etc/apk/keys/sonikki.pem
else
	opkg remove $(opkg list-installed 'luci-i18n-sonikki-*' | cut -d ' ' -f 1) luci-app-sonikki sonikki
	sed -i '/^src\/gz sonikki /d' /etc/opkg/customfeeds.conf
fi
rm -rf /etc/config/nikki /etc/nikki /var/log/nikki /var/run/nikki /usr/libexec/sonikki
