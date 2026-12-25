#!/usr/bin/env python3
"""Regenerates the china_ip nft sets from the BGP-based MetaCubeX geoip cn list.

An overseas range in these sets bypasses the core and no profile rule can bring it back, so the
script refuses a list that fails the anchor checks. See nikkinikki-org/OpenWrt-nikki#932.
"""
import ipaddress
import pathlib
import urllib.request

SOURCE = "https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/meta/geo/geoip/cn.list"
NFT_DIR = pathlib.Path(__file__).resolve().parent.parent / "sonikki/files/nftables"
SETS = {
    4: ("geoip_cn.nft", "china_ip", "ipv4_addr", 3000),
    6: ("geoip6_cn.nft", "china_ip6", "ipv6_addr", 800),
}
MAINLAND = ["223.5.5.5", "114.114.114.114", "119.29.29.29", "2400:3200::1", "240e::1"]
OVERSEAS = [
    "43.168.117.43",
    "43.146.64.170",
    "43.152.48.139",
    "8.8.8.8",
    "1.1.1.1",
    "2001:4860:4860::8888",
]


def main():
    with urllib.request.urlopen(SOURCE, timeout=60) as response:
        lines = response.read().decode().split()
    networks = {4: [], 6: []}
    for line in lines:
        network = ipaddress.ip_network(line)
        networks[network.version].append(network)

    def listed(address):
        ip = ipaddress.ip_address(address)
        return any(ip in network for network in networks[ip.version])

    errors = [f"{ip} is missing" for ip in MAINLAND if not listed(ip)]
    errors += [f"{ip} is listed" for ip in OVERSEAS if listed(ip)]
    errors += [
        f"only {len(networks[version])} IPv{version} prefixes"
        for version, (*_, minimum) in SETS.items()
        if len(networks[version]) < minimum
    ]
    if errors:
        raise SystemExit(f"Refusing {SOURCE}: {', '.join(errors)}")

    for version, (filename, set_name, set_type, _) in SETS.items():
        elements = "".join(
            f"\t\t\t{network},\n" for network in ipaddress.collapse_addresses(networks[version])
        )
        (NFT_DIR / filename).write_text(
            f"#!/usr/sbin/nft -f\n\ntable inet nikki {{\n\tset {set_name} {{\n\t\ttype {set_type}\n"
            f"\t\tflags interval\n\t\telements = {{\n{elements}\t\t}}\n\t}}\n}}\n"
        )
        print(f"{filename}: {len(networks[version])} prefixes")


main()
