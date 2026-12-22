# Settings

Every line of the answers file. Sample: [config.example.conf](https://github.com/3APA3A-3AHO3A/remnawave-node-setup/blob/main/config.example.conf). For anything missing the script asks or takes the default.

> The answers file defaults to the full set and a certificate from the panel, as it always has. For a basic install set `CERT_MODE="letsencrypt"` and `"n"` for what you do not need.

## Required

| Setting | What it is |
|---|---|
| `PANEL_IP` | panel IP; port 2222 opens to it |
| `REMNA_SECRET` | the node's `SECRET_KEY` from the panel |
| `SERVER_LABEL` | node name in notifications, up to 48 characters |
| `SSH_PUBLIC_KEY` | your public key, one line from the `.pub` file; the install does not start with an invalid key |
| `STUB_NAMES` | site domain, several separated by spaces |

## Node and site

| Setting | Default | What it is |
|---|---|---|
| `REMNANODE_VERSION` | `latest` | image version, for example `3.4.3` |
| `SITE_CONF` | — | path to your own nginx config on the server: [details](certificate.md#your-own-nginx-config) |
| `CERT_MODE` | `panel` | `letsencrypt`, `panel` or `manual`: [details](certificate.md) |
| `PANEL_HOSTKEY` | — | the panel server's SSH key, to skip comparing the fingerprint |
| `PANEL_SSH_PORT` | same as `SSH_PORT`; 22 if that one is random | the panel's SSH port for node-pull |

## Access

| Setting | Default | What it is |
|---|---|---|
| `ADMIN_USER` | `admin` | account with sudo |
| `ADMIN_PASS` | random | password for the emergency console |
| `SSH_PORT` | random, 20000–59999 | SSH port; the node's own ports (80, 443, 2222 and others) are not accepted |
| `SSH_EXTRA_KEYS` | — | more keys for the same account, one per line |
| `AGENT_USER` | `claude` | name of the AI agent account |
| `AGENT_SSH_KEYS` | — | agent keys; empty means no account |

## Network and monitoring

| Setting | Default | What it is |
|---|---|---|
| `MONITOR_IP` | same as `PANEL_IP` | who may reach 9100 (node_exporter) |
| `INSTALL_MONITOR` | `y` | metrics for remnawave-monitoring; `n` to skip |
| `UFW_EXTRA_PORTS` | — | more ports to open: `"8443/tcp 8443/udp"` |
| `MTU_MODE` | `auto` | `auto`, a number from 1280 to 1500, or `off` |
| `RKN_BLOCK` | `y` | [filter](network-filter.md) for scanner networks |
| `RKN_ALLOW` | — | addresses and networks the filter leaves alone |
| `RKN_LOG` | `y` | log of dropped connections |

## Xray and extras

| Setting | Default | What it is |
|---|---|---|
| `XRAY_FORK` | `y` | `y`: a [separate build](xray-core.md), `n`: the core from the image |
| `XRAY_FORK_REPO`, `XRAY_FORK_TAG` | pinned in the script | where the build comes from |
| `GEODATA` | `y` | Loyalsoldier geo databases |
| `INSTALL_WARP` | `y` in the sample | Cloudflare WARP |
| `INSTALL_WARP_NATIVE` | `y` in the sample | warp-native; skipped on servers in Russia |
| `INSTALL_PSIPHON` | `y` in the sample | Psiphon |
| `PSIPHON_REGION` | server's country | Psiphon exit country, two letters |
| `INSTALL_SPEEDTEST` | `y` in the sample | Speedtest |

If `INSTALL_WARP`, `INSTALL_WARP_NATIVE`, `INSTALL_PSIPHON` or `INSTALL_SPEEDTEST` is absent from the file, that part is not installed.

## Notifications

| Setting | Default | What it is |
|---|---|---|
| `SETUP_TG` | `y` | `n`: no notifications |
| `TG_BOT_TOKEN`, `TG_CHAT_ID` | — | bot token and chat; a supergroup id starts with `-100` |
| `TG_TOPIC_ID` | — | topic, if there are any |
| `TG_PROXY` | — | proxy, if `api.telegram.org` is unreachable: `socks5h://127.0.0.1:10808` |
| `INSTALL_XRAY_CLIENT` | `n` | proxy client on the node itself |
| `XRAY_SUB_URL` | — | subscription link for it |
| `XRAY_SUB_UA` | `remnawave-node-setup` | User-Agent of the subscription request |
| `XRAY_SUB_BALANCER` | — | balancer tag, if the subscription holds several configs |

## Finish

| Setting | Default | What it is |
|---|---|---|
| `AUTO_REBOOT` | `y` | `n`: do not reboot at the end |
