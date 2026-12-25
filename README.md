# OpenWrt-sonikki

中文 | [English](README.en.md)

[OpenWrt-nikki](https://github.com/nikkinikki-org/OpenWrt-nikki) 的 fork，把 mihomo 换成了用 Rust 写的代理内核 [Concord](https://github.com/concord-net/concord)。LuCI 页面、访问控制、混入和透明代理都来自 Nikki。

> [!NOTE]
> Sony 和 Concord 是其各自所有者的商标。sonikki 与索尼没有任何关系，也未获其赞助或认可。这里的 Concord 是代理内核，不是那款英雄射击游戏，希望它在线的时间能长一点。

## 和 Nikki 的区别

- **内置内核。** 每个安装包都带有对应架构的 Concord 官方二进制。
- **内核可以单独更新。** 在 LuCI 点“更新核心”，就会装上最新的 Concord，不用更新 sonikki 本体。更新时会校验 SHA-256，并用你的配置测试新内核；新内核跑不起来就自动换回旧的。
- **海外 IP 不再误绕过代理。** Nikki 的大陆 IP 列表混进了海外段（例如腾讯云的 `43.168.0.0/14`），这些流量根本不进内核（[#932](https://github.com/nikkinikki-org/OpenWrt-nikki/issues/932)）。sonikki 改用按 BGP 生成的 [MetaCubeX](https://github.com/MetaCubeX/meta-rules-dat) 数据，每次跟进 Concord 新版时一起刷新。
- **“更新面板”在 Concord 上可用。** Concord 自己没有下载面板的接口。
- **自动去掉 `masque` 和 `wireguard` 密钥里的换行。** mihomo 接受这种写法，Concord 会直接忽略这个节点。

## 要求

- OpenWrt 24.10 或 25.12，使用 firewall4
- 架构为 `aarch64_cortex-a53`、`aarch64_cortex-a72`、`aarch64_cortex-a76`、`aarch64_generic` 或 `x86_64`。Concord 没有为其他架构发布可用于 OpenWrt 的版本。
- 约 20 MB 可用闪存，更新内核时还要临时占用约 15 MB

## 安装

```shell
wget -O - https://seiry.github.io/OpenWrt-sonikki/install.sh | sh
```

它会添加带签名的软件源并安装 sonikki。**如果已经装了 Nikki，会直接替换并保留原有配置。** 两者都使用 `/etc/config/nikki` 和 `/etc/nikki`，不能同时安装。

以后通过软件源更新：

```shell
# OpenWrt 25.12
apk update && apk upgrade sonikki luci-app-sonikki
# OpenWrt 24.10
opkg update && opkg upgrade sonikki luci-app-sonikki
```

只想添加软件源，运行同一地址下的 `feed.sh`；要连同配置一起卸载，运行 `uninstall.sh`。安装包也可以在 [Releases](https://github.com/seiry/OpenWrt-sonikki/releases) 下载。

## 版本号

`0.1.1.3-r2` 表示 Concord `v0.1.1+3`，sonikki 的第 2 次修订。流水线每小时检查一次 Concord 新版，在 OpenWrt 24.10 和 25.12 上通过端到端测试后，自动发布对应的 `-r1`。

如果你点过“更新核心”，之后安装包里带的内核可能比它旧。这时以安装包为准，再点一次“更新核心”即可。

## 不支持

- `mesh.tailscale`：安装包没有带 `libconcord_tsnet.so`
- Concord 没有实现的 mihomo 选项，见[它的兼容性说明](https://github.com/concord-net/concord/blob/main/docs/compatibility.md)

## 校验下载

```shell
gh attestation verify sonikki_<version>_<arch>_<branch>.tar.gz -R seiry/OpenWrt-sonikki
```

## 编译

```shell
echo "src-git sonikki https://github.com/seiry/OpenWrt-sonikki.git;main" >> feeds.conf.default
./scripts/feeds update -a && ./scripts/feeds install -a
make package/luci-app-sonikki/compile
```

要发布改动，把 `sonikki/Makefile` 和 `luci-app-sonikki/Makefile` 的 `PKG_RELEASE` 一起加一，推送到 `main`。

## 致谢

[Nikki](https://github.com/nikkinikki-org/OpenWrt-nikki)（Joseph Mory 和各位贡献者）、[Concord](https://github.com/concord-net/concord)（chen08209），以及最早做这件事的 [nikki-concord](https://github.com/user-7392/nikki-concord)。共用页面的用法大多可以在 [Nikki 的 Wiki](https://github.com/nikkinikki-org/OpenWrt-nikki/wiki) 找到。许可证为 GPL-3.0。
