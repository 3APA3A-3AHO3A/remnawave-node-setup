# What gets installed and why

## Always

| Part | Why | How it is set up |
|---|---|---|
| Remnawave node | the node itself | `/opt/remnanode/docker-compose.yml`, host network, port 2222 |
| Docker | runs the node container | logs 10 MB × 3 |
| nginx | the site on your domain | site files in `/var/www/stub`; put your own page there |
| SSH access | stop password guessing | `/etc/ssh/sshd_config.d/00-hardening.conf`: own port, keys only, root closed. Rolled back on error |
| UFW | open only what is needed | SSH, 80, 443/tcp and 443/udp for everyone; 2222 for the panel; 9100 for monitoring |
| Torrent blocking | fewer complaints to the hoster | 6 rules in `/etc/ufw/before.rules` |
| fail2ban | bans for brute force | 4 failed logins: a day, repeated: a week |
| Security updates | close vulnerabilities without you | unattended-upgrades |
| Swap | survive low memory | a 2 GB swap file |
| sysctl | more connections and speed | `/etc/sysctl.d/99-vpn-tune.conf`: BBR, 16 MB buffers, 262144 connections, IPv6 off |
| RPS | spread network receive over all cores | the `node-rps` service; does nothing on a single core |
| MTU | no lost large packets | the path is measured; a value below 1500 is pinned |
| Time | certificates and logs | UTC, chrony |
| Accounting and audit | know what happened | node_exporter, vnstat (traffic), etckeeper (history of `/etc`), lynis (audit), mtr |
| Stale connection cleanup | no pile of abandoned sockets | every 10 minutes drops FIN-WAIT-2 where the client has been silent for over 10 minutes |

## Optional

| Part | Why | Menu |
|---|---|---|
| Network filter | do not answer scanners: [details](network-filter.md) | 2 → 28 |
| Telegram notifications | know when the node goes down or someone logs in | 2 → 11 |
| Loyalsoldier geo databases | domain and address lists for Xray rules, fresher than in the image | 2 → 25 |
| Separate Xray core | another version or build: [details](xray-core.md) | 2 → 30 |
| Cloudflare WARP | an outgoing connection through Cloudflare's network, SOCKS5 on `127.0.0.1:6000` | 2 → 1 |
| WARP watchdog | reconnects WARP when it is down for over 2 minutes | 2 → 32 |
| warp-native | WARP as a separate network interface, `warp` | 2 → 26 |
| Psiphon | an outgoing connection through the Psiphon network, SOCKS5 on port 1080 | 2 → 27 |
| Proxy client for notifications | when the server cannot open `api.telegram.org` | 2 → 29 |
| Metrics for monitoring | every minute checks the node's egresses and Xray memory, tracks the age of geo databases; installed by a script from [remnawave-monitoring](https://github.com/3APA3A-3AHO3A/remnawave-monitoring) | 2 → 31 |
| AI agent account | a separate login for an agent that maintains the server over SSH | 2 → 24 |
| Speedtest | measure speed | 2 → 9 |

WARP and Psiphon redirect nothing by themselves. Xray uses them only after you add an outbound to the profile; the report has a ready block. Check that these services are allowed where your server runs.

## Details

### Geo databases

The script puts `geoip.dat`, `geosite.dat` and `geosite-ru.dat` into `/opt/remnanode/geodata`. The third file is a list of domains with restricted access in Russia by [runetfreedom](https://github.com/runetfreedom/russia-blocked-geosite), used by profiles with an `ext:geosite-ru.dat` rule. The first two are checked by SHA-256; the third has no published checksum, so its size is checked.

After that the Xray core updates the databases itself, using the `geodata` block in the panel profile, without restarting the node.

### WARP watchdog

Once a minute it checks the status and the way out to the internet. It reconnects at most once in 4 minutes and restarts the service on every third attempt in a row. At night, at 4 a.m. Moscow time, it restarts the service if it uses over 400 MB of memory.

- threshold and hour: `MEM_LIMIT_MB`, `MEM_HOUR` in `/etc/remnawave-node-setup/warp-watchdog.conf`;
- pause: `sudo touch /etc/remnawave-node-setup/warp-watchdog.off`;
- log: `journalctl -t warp-watchdog`.

### Stale connection cleanup

It does not touch live clients: it drops only connections the server has already closed. Look without changing anything: `sudo finwait-reaper --dry`. Turn off: `sudo touch /etc/remnawave-node-setup/finwait-reaper.off`.

### RPS

Undo: `sudo node-rps off && sudo systemctl disable node-rps`.

### Proxy client for notifications

Xray from the official release, listening only on `127.0.0.1:10808` (socks) and `10809` (http). It takes its config from your subscription and refreshes it every 6 hours. A new config is applied only if it passes the check and opens Telegram. Log: `journalctl -t xray-sub`.

### Third-party scripts

warp-native, Psiphon, Speedtest, Docker and the benchmarks in the menu are installed by their authors' scripts. Their code is downloaded from their sites at install time.

## Files on the server

| Path | What it holds |
|---|---|
| `/root/node-install-report.txt` | install report |
| `/var/log/node-setup.log` | full log |
| `/etc/remnawave-node-setup/install.conf` | your answers |
| `/etc/remnawave-node-setup/backup/` | copies of replaced files |
| `/etc/remnawave-notify.env` | Telegram token and node name |
| `/etc/nginx/ssl/` | site certificate |
| `/opt/remnanode/` | node container, geo databases, separate core |

Files with secrets are readable by root only (mode 600); `docker-compose.yml` also by your account.
