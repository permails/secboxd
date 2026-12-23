# secboxd

`secboxd` is the native `ucode` firewall and threat-intelligence daemon for `luci-app-secbox` on OpenWrt / ImmortalWrt. It replaces legacy shell-based `banIP` scripts with a persistent `uloop` daemon that manages `nftables` sets (`table inet secbox`), dynamic domain resolution, threat feeds, GeoIP/ASN lists, and brute-force log monitoring entirely in memory.

## Architecture

- **Persistent Event-Driven Daemon**: Written in `ucode` (`/usr/sbin/secboxd`), managed by `procd` (`/etc/init.d/secbox`), exposing the `luci.secbox` object on `ubus`.
- **Zero Routine Flash Wear**: DDNS resolution caches, downloaded threat feeds, GeoIP lookups, brute-force auto-bans (with kernel TTL timeouts), and runtime statistics are stored in RAM (`tmpfs` under `/tmp` and `nftables` kernel sets). Flash is only written when saving UCI configuration or editing static rule files.
- **Non-Blocking Feed Synchronization**: Local allowlist/blocklist sets and cached feeds are loaded into `nftables` immediately; remote feed downloads execute via a background shell worker into `${ban_basedir}/secbox-cache` and atomically reload sets upon completion via `luci.secbox _feeds_ready`.
- **OpenWrt Subsystem Integration**:
  - Listens to `ubus` `network.interface` events alongside `procd` interface triggers (`wan`, `wan6`, `wan_6`) and a periodic network-state check to keep WAN uplinks, physical devices, and LAN addresses synchronized on PPPoE reconnects.
  - Reads system logs via OpenWrt `logd` (`ubus` `log.read`) or a configured `ban_logreadfile`.
  - Reads configuration via `uci` (`/etc/config/secbox`).

## Requirements

Runtime packages required on OpenWrt (declared in `Makefile`):

- `ucode`, `ucode-mod-ubus`, `ucode-mod-uloop`, `ucode-mod-uci`, `ucode-mod-fs`, `ucode-mod-log` (optional; falls back to `logger` if unavailable)
- `nftables`, `kmod-nft-core`
- `curl` (or `uclient-fetch` / `wget` / `aria2c`), `ca-bundle`
- `msmtp` (optional, for e-mail status reports)

## File Layout

| Path | Purpose |
| :--- | :--- |
| `/usr/sbin/secboxd` | Main `ucode` daemon executable |
| `/etc/init.d/secbox` | `procd` init script and interface/config triggers |
| `/etc/config/secbox` | UCI configuration (`global` section) |
| `/etc/secbox/secbox.allowlist` | User allowlist entries (IPv4/IPv6, CIDR, MAC, domains) |
| `/etc/secbox/secbox.blocklist` | User blocklist entries (IPv4/IPv6, CIDR, MAC, domains) |
| `/etc/secbox/secbox.feeds` | Default threat feed, country, and ASN definitions (JSON) |
| `/etc/secbox/secbox.custom.feeds` | Optional user override feed definitions (JSON) |
| `/etc/secbox/secbox.countries` | Country code, RIR region, and country name mappings |
| `/tmp/secbox-work` | Temporary runtime scripts and transient artifacts (RAM) |
| `/tmp/secbox-cache` | Default cached feed/allowURL extracts (`${ban_basedir}/secbox-cache`, RAM) |
| `/usr/share/rpcd/acl.d/luci-app-secbox.json` | RPCD access control list for LuCI |

## Firewall Enforcement (`table inet secbox`)

On startup or reload (when `ban_enabled='1'`), `secboxd` creates an atomic `inet secbox` table containing:

- **Core Sets**:
  - `allowlist.v4`, `allowlist.v6`, `allowlist.4MAC`, `allowlist.6MAC`
  - `blocklist.v4`, `blocklist.v6`, `blocklist.4MAC`, `blocklist.6MAC` (configured with interval + timeout flags when `ban_nftexpiry` is set)
  - Dynamic sets for enabled feeds (`<feed>.v4` / `<feed>.v6`), countries (`country.*` or `country_<cc>.*`), and ASNs (`asn.*` or `asn_<id>.*`)
- **Chains**:
  - `_reject`: TCP reset / ICMPv6-ICMP admin-prohibited rejection helper
  - `wan-input`: Protects router ingress (invalid state/TCP flag drops, ICMP/SYN/UDP rate guards, optional BCP38 bogon filtering excluding private WAN uplinks, `ban_allowflag` port bypasses, allowlist, blocklist/feeds, or strict `ban_allowlistonly`)
  - `wan-forward`: Filters routed WAN-to-LAN traffic
  - `lan-forward`: Enforces VLAN rules (`ban_vlanallow` / `ban_vlanblock`) and outbound blocklists

## Background Timers and Automation

- **Domain / DDNS Refresh (`ban_ddns_interval`, default `600` seconds)**: Re-resolves domains listed in `secbox.allowlist` and `secbox.blocklist` using `nslookup` (optionally via `ban_resolver`). Differences are diffed in memory (`state.ddns_cache`), updating `nftables` sets only when resolved IPs actually change.
- **Brute-Force Log Monitor (every `4` seconds)**: Inspects recent log lines against `ban_logterm` patterns. When failed attempts from a non-private, non-allowlisted IPv4 or IPv6 address reach `ban_logcount` within `ban_logwindow` seconds, the IP (or `/24` / `/64` subnet if `ban_autoblocksubnet='1'`) is inserted into `blocklist.v4` / `blocklist.v6` in RAM with timeout `ban_nftexpiry`.
- **WAN / LAN Monitor (`ubus` listener + `15` second check)**: Detects WAN device, uplink IPv4/IPv6, or LAN address changes and refreshes `allowlist` uplink entries automatically.
- **Feed Refresh Timer (`ban_feed_interval`)**: Periodically re-fetches remote blocklists, GeoIP countries/regions, ASNs, and `ban_allowurl` lists when set to a positive interval.

## ubus RPC API (`luci.secbox`)

All administrative and status endpoints are published under `luci.secbox`:

| Method | Access | Arguments | Description |
| :--- | :--- | :--- | :--- |
| `status` | read | `ubus_rpc_session` | Service status, rule counts, hits, WAN/LAN state, `metrics` (`/proc/*`), and run flags |
| `start` | write | `ubus_rpc_session` | Enables (`ban_enabled='1'`) and starts `table inet secbox` |
| `stop` | write | `ubus_rpc_session` | Deletes `table inet secbox` and marks service disabled |
| `restart` | write | `ubus_rpc_session` | Reinitializes config, nftables table, local sets, timers, and background feeds |
| `reload` | write | `ubus_rpc_session` | Reloads configuration, nftables rules, and remote feeds |
| `reload_local` | write | `ubus_rpc_session` | Reloads `/etc/secbox/secbox.allowlist` and `secbox.blocklist` without restarting |
| `refresh_wan` | write | `ubus_rpc_session` | Re-detects WAN/LAN network state and reapplies protection |
| `refresh_ddns` | write | `ubus_rpc_session` | Immediately re-resolves all domains in allowlist and blocklist |
| `_feeds_ready` | internal | `ubus_rpc_session` | Internal callback triggered by the background feed fetcher upon completion |
| `list_rules` | read | `list`, `kind`, `page`, `limit`, `search` | Paginated rule query (`kind`: `all`, `domain`, or `static`) with cached DDNS IPs |
| `add_rule` | write | `list`, `value`, `comment` | Adds IPv4/IPv6, CIDR, MAC, or domain entry and reloads local sets |
| `del_rule` | write | `list`, `value` | Removes entry from list file and auto-ban table, then reloads sets |
| `search` | read | `query` | Searches active `nftables` sets for matching elements and hit counters |
| `report` | read | `ubus_rpc_session` | Returns detailed per-set element/hit stats, flood counters, and optional `map_data` |
| `content` | read | `set`, `only_hits` | Lists elements of a set, optionally filtered to elements with `packets > 0` |
| `read_logs` | read | `lines` | Reads recent log entries from `ban_logreadfile` or `ubus` `log.read` |

## CLI Usage

Manage the daemon through `procd` or direct `ubus` calls:

```sh
# Service lifecycle
/etc/init.d/secbox start
/etc/init.d/secbox stop
/etc/init.d/secbox restart
/etc/init.d/secbox reload

# Direct ubus queries and actions
ubus call luci.secbox status
ubus call luci.secbox refresh_ddns
ubus call luci.secbox reload_local
ubus call luci.secbox report
ubus call luci.secbox search '{"query":"203.0.113.1"}'
```

## Rule File Format

Both `/etc/secbox/secbox.allowlist` and `/etc/secbox/secbox.blocklist` support one entry per line with optional inline `#` comments:

```text
home.example.com # Home DDNS
192.168.1.100 # Office NAS
10.0.0.0/24 # Internal subnet
AA:BB:CC:DD:EE:FF # Trusted workstation
```

- Entries matching domain syntax are automatically classified as `domain` targets and kept up to date in RAM via `nslookup`.
- IPv4, IPv6, CIDR subnets, and MAC addresses are loaded directly into the corresponding `nftables` sets.

## Versioning

`secboxd` and `luci-app-secbox` follow a `YY.MM` calendar versioning convention (following the transition from legacy `1.26.8` to `26.11`):

- **Version format**: `YY.MM` (2-digit year `.` 2-digit month, e.g., `26.11` for November 2026, `26.12` for December 2026).
- **OpenWrt package (`Makefile`)**: `PKG_VERSION:=<YY.MM>` paired with `PKG_RELEASE:=1` (producing packages such as `luci-app-secbox_26.12-1_all.ipk`).
- **Git release tags**: `v<YY.MM>` (e.g., `v26.12`).
- **Daemon identifiers (`/usr/sbin/secboxd`)**: `VERSION = '<YY.MM>'` and `BACKEND_VER = '<YY.MM>-ucode'`.

## Author and License

- **Author / Maintainer**: `permails <logo@permails.com>`
- **Repository**: `https://github.com/permails/luci-app-secbox`
- **License**: `Apache-2.0`

