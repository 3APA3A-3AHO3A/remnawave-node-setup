# Параметры

Все строки файла ответов. Образец: [config.example.conf](https://github.com/3APA3A-3AHO3A/remnawave-node-setup/blob/main/config.example.conf). Чего нет в файле, скрипт спросит или возьмёт значение по умолчанию.

> В файле ответов по умолчанию включён полный набор и сертификат с панели: так он работал всегда. Для базовой установки поставьте `CERT_MODE="letsencrypt"` и `"n"` у того, что не нужно.

## Обязательные

| Параметр | Что это |
|---|---|
| `PANEL_IP` | IP панели, ему откроется порт 2222 |
| `REMNA_SECRET` | `SECRET_KEY` ноды из панели |
| `SERVER_LABEL` | имя ноды в уведомлениях, до 48 символов |
| `SSH_PUBLIC_KEY` | ваш публичный ключ |
| `STUB_NAMES` | домен сайта несколько через пробел |

## Нода и сайт

| Параметр | По умолчанию | Что это |
|---|---|---|
| `REMNANODE_VERSION` | `latest` | версия образа, например `3.4.3` |
| `SITE_CONF` | — | путь к своему конфигу nginx на сервере: [подробно](certificate.md#свой-конфиг-nginx) |
| `CERT_MODE` | `panel` | `letsencrypt`, `panel` или `manual`: [подробно](certificate.md) |
| `PANEL_HOSTKEY` | — | ключ SSH сервера панели, чтобы не сверять отпечаток вручную |
| `PANEL_SSH_PORT` | как `SSH_PORT` | порт SSH панели для node-pull |

## Доступ

| Параметр | По умолчанию | Что это |
|---|---|---|
| `ADMIN_USER` | `admin` | учётка с sudo |
| `ADMIN_PASS` | случайный | пароль для аварийной консоли |
| `SSH_PORT` | случайный, 20000–59999 | порт SSH |
| `SSH_EXTRA_KEYS` | — | ещё ключи той же учётке, по одному на строку |
| `AGENT_USER` | `claude` | имя учётки ИИ-агента |
| `AGENT_SSH_KEYS` | — | ключи агента; пусто — учётка не создаётся |

## Сеть и мониторинг

| Параметр | По умолчанию | Что это |
|---|---|---|
| `MONITOR_IP` | как `PANEL_IP` | кому открыть 9100 (node_exporter) |
| `INSTALL_MONITOR` | `y` | метрики для remnawave-monitoring; `n` — не ставить |
| `UFW_EXTRA_PORTS` | — | дополнительные порты: `"8443/tcp 8443/udp"` |
| `MTU_MODE` | `auto` | `auto`, число 1280–1500 или `off` |
| `RKN_BLOCK` | `y` | [фильтр сетей](network-filter.md) сканеров |
| `RKN_ALLOW` | — | адреса и сети, которые фильтр не трогает |
| `RKN_LOG` | `y` | журнал отброшенных |

## Xray и дополнения

| Параметр | По умолчанию | Что это |
|---|---|---|
| `XRAY_FORK` | `y` | `y` — [отдельная сборка](xray-core.md), `n` — ядро из образа |
| `XRAY_FORK_REPO`, `XRAY_FORK_TAG` | закреплены в скрипте | откуда брать сборку |
| `GEODATA` | `y` | geo-базы Loyalsoldier |
| `INSTALL_WARP` | `y` в образце | Cloudflare WARP |
| `INSTALL_WARP_NATIVE` | `y` в образце | warp-native, на серверах в РФ пропускается |
| `INSTALL_PSIPHON` | `y` в образце | Psiphon |
| `PSIPHON_REGION` | страна сервера | страна выхода Psiphon, две буквы |
| `INSTALL_SPEEDTEST` | `y` в образце | Speedtest |

Если строки `INSTALL_WARP`, `INSTALL_WARP_NATIVE`, `INSTALL_PSIPHON` или `INSTALL_SPEEDTEST` в файле нет совсем, эта часть не ставится.

## Уведомления

| Параметр | По умолчанию | Что это |
|---|---|---|
| `SETUP_TG` | `y` | `n` — без уведомлений |
| `TG_BOT_TOKEN`, `TG_CHAT_ID` | — | токен бота и чат; id супергруппы начинается с `-100` |
| `TG_TOPIC_ID` | — | топик, если они есть |
| `TG_PROXY` | — | прокси, если `api.telegram.org` недоступен: `socks5h://127.0.0.1:10808` |
| `INSTALL_XRAY_CLIENT` | `n` | прокси-клиент на самой ноде |
| `XRAY_SUB_URL` | — | ссылка подписки для него |
| `XRAY_SUB_UA` | `remnawave-node-setup` | User-Agent запроса подписки |
| `XRAY_SUB_BALANCER` | — | тег балансировщика, если в подписке несколько конфигов |

## Завершение

| Параметр | По умолчанию | Что это |
|---|---|---|
| `AUTO_REBOOT` | `y` | `n` — не перезагружать сервер в конце |
