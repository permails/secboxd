# secboxd

Native `ucode` firewall and threat-intelligence daemon for OpenWrt (`table inet secbox`).

`secboxd` is the core backend daemon for [luci-app-secbox](https://github.com/permails/luci-app-secbox). Install `luci-app-secbox` alongside `secboxd` for the full LuCI web interface, or use `secboxd` standalone via `ubus` and CLI.

## Features

- **Native `ucode` + `nftables`**: Persistent `uloop` service managing `table inet secbox` (`wan-input`, `wan-forward`, `lan-forward`) without shell overhead.
- **Zero Routine Flash Wear**: DDNS resolutions, threat feeds, GeoIP/ASN sets, and auto-banned attacker IPs run in RAM (`tmpfs` and kernel sets).
- **Domain & DDNS Auto-Refresh**: Resolves domains in RAM every `600` seconds (`ban_ddns_interval`) and updates `nftables` only when IPs change.
- **Threat Feeds, GeoIP & Auto-Ban**: Background feed/GeoIP/ASN fetching (`/etc/secbox/secbox.feeds`), `ubus` WAN hotplug sync, and real-time brute-force log blocking.

## Related Packages

- **Frontend UI**: [luci-app-secbox](https://github.com/permails/luci-app-secbox) (LuCI views, RPCD ACLs, and i18n)
- **Runtime Dependencies**: `ucode`, `ucode-mod-ubus`, `ucode-mod-uloop`, `ucode-mod-uci`, `ucode-mod-fs`, `ucode-mod-log`, `nftables`, `kmod-nft-core`, `curl`, `ca-bundle`, `rpcd`

## Build & Installation

Place this repository under `package/secboxd` in your OpenWrt buildroot:

```sh
git clone https://github.com/permails/secboxd.git package/secboxd
make package/secboxd/compile V=s
```

To use the web interface, install [luci-app-secbox](https://github.com/permails/luci-app-secbox) as well.

## Files & Usage

- Daemon & Service: `/usr/sbin/secboxd`, `/etc/init.d/secbox`
- Config & Lists: `/etc/config/secbox`, `/etc/secbox/secbox.{allowlist,blocklist,feeds,custom.feeds,countries}`
- RAM Cache: `/tmp/secbox-cache`, `/tmp/secbox-work`

```sh
# Service management
/etc/init.d/secbox start|stop|restart|reload

# ubus interface (used by luci-app-secbox)
ubus -v list luci.secbox
ubus call luci.secbox status
ubus call luci.secbox refresh_ddns
ubus call luci.secbox report
```

## Versioning

Follows the `YY.MM` calendar versioning scheme (replacing earlier `1.26.x`, e.g., `26.11`, `26.12`), matching `PKG_VERSION` in `Makefile`, `v<YY.MM>` release tags, and `VERSION` in `secboxd`.

## Acknowledgments

`secboxd` is inspired by and refactored from the OpenWrt **banIP** project ([openwrt/packages/net/banip](https://github.com/openwrt/packages/tree/master/net/banip)). Special thanks to **Dirk Brenken (dibdot)** and all banIP contributors for the original architecture and rule design.

## Author & License

- **Author / Maintainer**: permails <logo@permails.com>
- **License**: Apache-2.0
