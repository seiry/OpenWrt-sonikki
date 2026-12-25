# OpenWrt-sonikki

[中文](README.md) | English

A fork of [OpenWrt-nikki](https://github.com/nikkinikki-org/OpenWrt-nikki) that runs [Concord](https://github.com/concord-net/concord), a proxy core written in Rust, instead of mihomo. The LuCI pages, access control, mixin and transparent proxy are Nikki's.

> [!NOTE]
> Sony and Concord are trademarks of their respective owners. Sonikki is not affiliated with, sponsored by or endorsed by Sony. The Concord in this project is a proxy core, not the hero shooter, and we hope it stays online longer.

## What is different from Nikki

- **The core is bundled.** Every package contains the official Concord release binary for its architecture.
- **Core updates on their own.** `Update Core` in LuCI installs the latest Concord release without updating sonikki. It checks the SHA-256, tests your profile with the new core, and goes back to the old core if the new one does not stay up.
- **Overseas addresses no longer bypass the proxy.** Nikki's mainland China list contains overseas ranges, such as Tencent Cloud's `43.168.0.0/14`, and traffic to them never reaches the core ([#932](https://github.com/nikkinikki-org/OpenWrt-nikki/issues/932)). Sonikki builds the list from the BGP-based [MetaCubeX](https://github.com/MetaCubeX/meta-rules-dat) data and refreshes it with every Concord update.
- **`Update Dashboard` works with Concord,** which has no download API of its own.
- **Line breaks inside `masque` and `wireguard` keys are removed,** because Concord ignores such proxies while mihomo accepts them.

## Requirements

- OpenWrt 24.10 or 25.12 with firewall4
- `aarch64_cortex-a53`, `aarch64_cortex-a72`, `aarch64_cortex-a76`, `aarch64_generic` or `x86_64`. Concord publishes no OpenWrt-compatible build for other architectures.
- About 20 MB of free flash, and about 15 MB more while the core updates

## Install

```shell
wget -O - https://seiry.github.io/OpenWrt-sonikki/install.sh | sh
```

This adds the signed feed and installs sonikki. **If Nikki is installed, it is replaced and its configuration is kept:** both use `/etc/config/nikki` and `/etc/nikki`, so they cannot be installed together.

Later versions arrive through the feed:

```shell
# OpenWrt 25.12
apk update && apk upgrade sonikki luci-app-sonikki
# OpenWrt 24.10
opkg update && opkg upgrade sonikki luci-app-sonikki
```

To add only the feed, run `feed.sh` from the same address. To remove sonikki with its configuration, run `uninstall.sh`. Packages are also attached to each [release](https://github.com/seiry/OpenWrt-sonikki/releases).

## Versions

`0.1.1.3-r2` is Concord `v0.1.1+3`, second sonikki revision. A workflow looks for a new Concord release every hour and publishes `-r1` for it once the packages pass the end-to-end tests on OpenWrt 24.10 and 25.12.

A later package can contain an older core than the one `Update Core` installed. The package wins; press `Update Core` again.

## Not supported

- `mesh.tailscale`, because the packages leave out `libconcord_tsnet.so`
- mihomo options that Concord does not have, see [its compatibility notes](https://github.com/concord-net/concord/blob/main/docs/compatibility.md)

## Verifying a download

```shell
gh attestation verify sonikki_<version>_<arch>_<branch>.tar.gz -R seiry/OpenWrt-sonikki
```

## Building

```shell
echo "src-git sonikki https://github.com/seiry/OpenWrt-sonikki.git;main" >> feeds.conf.default
./scripts/feeds update -a && ./scripts/feeds install -a
make package/luci-app-sonikki/compile
```

To release a change, raise `PKG_RELEASE` in both `sonikki/Makefile` and `luci-app-sonikki/Makefile` and push to `main`.

## Credits

[Nikki](https://github.com/nikkinikki-org/OpenWrt-nikki) by Joseph Mory and its contributors, [Concord](https://github.com/concord-net/concord) by chen08209, and [nikki-concord](https://github.com/user-7392/nikki-concord), which did this first. Usage questions about the shared pages are mostly answered in the [Nikki wiki](https://github.com/nikkinikki-org/OpenWrt-nikki/wiki). Licensed under GPL-3.0.
