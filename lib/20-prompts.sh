# ##########################################################################
#  ОПРОС
#  Всё, что спрашивается у пользователя, и проверка введённого
# ##########################################################################

# Можно ли задать вопрос. Без файла ответов — всегда. С файлом ответов — только
# то, чего в нём нет, и только если есть терминал (ASK_MISSING ставит 99-main):
# починка по --repair и запуск без терминала не спрашивают ничего.
can_ask() {
    if [[ -z "$NONINTERACTIVE" || -n "${ASK_MISSING:-}" ]]; then return 0; fi
    return 1
}

ask_panel_ip() {
    [[ -z "${PANEL_IP:-}" ]] && can_ask && ui_info "адрес сервера, где стоит панель Remnawave: только ему откроется порт ноды $NODE_PORT"
    PANEL_IP=$(echo "${PANEL_IP:-}" | tr -d '[:space:]')
    while [[ ! "$PANEL_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; do
        can_ask || { echo "  [СБОЙ] PANEL_IP в конфиге не задан или некорректен"; return 1; }
        read -ep "IP панели Remnawave: " PANEL_IP || return 1
        PANEL_IP=$(echo "$PANEL_IP" | tr -d '[:space:]')
        [[ "$PANEL_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || echo -e "\e[31m[Ошибка]\e[0m Введите корректный IPv4."
    done
    return 0
}

# --- Сервер мониторинга ------------------------------------------------------
# node_exporter (9100) открывается только серверу мониторинга. Он не обязан
# стоять на панели этой ноды: одна Grafana может смотреть ноды нескольких
# панелей (например, резервной). Тогда 9100 с IP панели — мимо: мониторинг
# не достучится и поднимет тревогу. Поэтому спрашиваем отдельно; Enter — тот
# же адрес, что у панели. IP в скрипте не храним: только ответ или конфиг.
ask_monitor_ip() {
    MONITOR_IP=$(echo "${MONITOR_IP:-}" | tr -d '[:space:]')
    if [[ -n "$MONITOR_IP" && ! "$MONITOR_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        can_ask || { echo "  [СБОЙ] MONITOR_IP в конфиге некорректен: $MONITOR_IP"; return 1; }
        echo -e "\e[31m[Ошибка]\e[0m MONITOR_IP «$MONITOR_IP» — не IPv4."
        MONITOR_IP=""
    fi
    if [[ -z "$MONITOR_IP" ]] && can_ask; then
        while :; do
            read -ep "IP сервера мониторинга (ему откроется 9100; Enter — тот же, что у панели, ${PANEL_IP:-—}): " MONITOR_IP
            MONITOR_IP=$(echo "$MONITOR_IP" | tr -d '[:space:]')
            [[ -z "$MONITOR_IP" ]] && { MONITOR_IP="${PANEL_IP:-}"; break; }
            [[ "$MONITOR_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] && break
            echo -e "\e[31m[Ошибка]\e[0m Введите корректный IPv4 или Enter."
        done
    fi
    if [[ -z "$MONITOR_IP" ]]; then
        echo "  MONITOR_IP не задан: 9100 (node_exporter) откроется с IP панели ${PANEL_IP:-—}."
        echo "  Если мониторинг на другом сервере (нода резервной панели), задайте MONITOR_IP в файле ответов."
    fi
    return 0
}

ask_secret() {
    [[ -z "${REMNA_SECRET:-}" ]] && can_ask && ui_info "в панели: Nodes → создать ноду → скопировать SECRET_KEY"
    REMNA_SECRET=$(echo "${REMNA_SECRET:-}" | tr -d '[:space:]')
    while [[ -z "$REMNA_SECRET" ]]; do
        can_ask || { echo "  [СБОЙ] REMNA_SECRET в конфиге не задан или некорректен"; return 1; }
        read -ep "SECRET_KEY ноды: " REMNA_SECRET || return 1
        REMNA_SECRET=$(echo "$REMNA_SECRET" | tr -d '[:space:]')
    done
    return 0
}

# --- Имя ноды ---------------------------------------------------------------
# Как ноду зовут в Telegram и в строке ключа на панели: «Node 1».
# Нужно всегда: по этому имени строка node-pull на панели отличается от других.
validate_node_label() {
    SERVER_LABEL=$(printf '%s' "${SERVER_LABEL:-}" | tr -d "\"'"'\\`$\r\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
    [[ -n "$SERVER_LABEL" ]] && (( ${#SERVER_LABEL} <= 48 )) && return 0
    return 1
}

ask_node_label() {
    while ! validate_node_label; do
        can_ask || { echo "  [СБОЙ] SERVER_LABEL в конфиге не задан (или длиннее 48 символов)"; return 1; }
        read -ep "Имя ноды, как вам удобно (например, Node 1): " SERVER_LABEL || return 1
    done
    return 0
}

# --- Сайт ноды ---------------------------------------------------------------
# Есть свой конфиг nginx (SITE_CONF в файле ответов или сохранённый раньше)?
site_custom() {
    [[ -n "${SITE_CONF:-}" || -s "$SITE_CUSTOM" ]] && return 0
    return 1
}

# Имена нужны встроенному конфигу и Let's Encrypt; со своим конфигом их можно не задавать
validate_site() {
    STUB_NAMES=$(printf '%s' "${STUB_NAMES:-$STUB_NAMES_DEFAULT}" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//')
    if [[ -n "$STUB_NAMES" ]] || ! site_custom || [[ "$(cert_mode)" == letsencrypt ]]; then
        [[ "$STUB_NAMES" =~ ^[a-zA-Z0-9.\ -]+$ ]] || return 1
    fi
    return 0
}

ask_site() {
    if [[ -n "${SITE_CONF:-}" && ! -s "$SITE_CONF" ]]; then
        echo "  [СБОЙ] нет файла $SITE_CONF (SITE_CONF — свой конфиг сайта nginx)"
        return 1
    fi
    local r
    while ! validate_site; do
        can_ask || { echo "  [СБОЙ] STUB_NAMES (домен сайта ноды) в конфиге не задан или некорректен"; return 1; }
        read -ep "Домен сайта ноды, несколько — через пробел (например, www.example.com) [${STUB_NAMES:-}]: " r || return 1
        r=$(printf '%s' "$r" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//'); [[ -n "$r" ]] && STUB_NAMES="$r"
        validate_site || echo -e "\e[31m[Ошибка]\e[0m Нужно хотя бы одно имя: латиница, цифры, точки и дефисы."
    done
    return 0
}

# --- Сертификат сайта --------------------------------------------------------
# Вопрос только в интерактиве: файл ответов без CERT_MODE означает panel, как
# и раньше. На уже настроенной ноде Enter оставляет то, что есть.
ask_cert_mode() {
    [[ -n "$NONINTERACTIVE" ]] && return 0
    local a def=1
    case "${CERT_MODE:-}" in panel) def=2 ;; manual) def=3 ;; esac
    ui_info "сертификат нужен сайту на вашем домене:"
    echo "  1) Let's Encrypt: получить и обновлять здесь (домен должен указывать на этот сервер)"
    echo "  2) С панели: один сертификат на все ноды (набор node-pull нужно подготовить на панели)"
    echo "  3) Положу свой файл сам"
    while true; do
        read -ep "Сертификат [$def]: " a || a=""
        a=$(echo "$a" | tr -d '[:space:]')
        case "${a:-$def}" in
            1) CERT_MODE="letsencrypt"; ui_info "выбирая Let's Encrypt, вы принимаете его условия: https://letsencrypt.org/repository/"; break ;;
            2) CERT_MODE="panel"; break ;;
            3) CERT_MODE="manual"; break ;;
        esac
        ui_warn "введите 1, 2 или 3"
    done
    return 0
}

# --- Набор компонентов -------------------------------------------------------
# Базовый и полный наборы заполняют только то, что ещё не выбрано: повторная
# установка с сохранёнными ответами ничего не меняет.
kit_apply() {
    local v
    case "$1" in
        base)
            for v in INSTALL_WARP INSTALL_WARP_NATIVE INSTALL_PSIPHON INSTALL_SPEEDTEST \
                     INSTALL_XRAY_CLIENT GEODATA XRAY_FORK; do
                [[ -n "${!v:-}" ]] || printf -v "$v" 'n'
            done ;;
        full)
            for v in INSTALL_WARP INSTALL_WARP_NATIVE INSTALL_PSIPHON INSTALL_SPEEDTEST GEODATA XRAY_FORK INSTALL_MONITOR; do
                [[ -n "${!v:-}" ]] || printf -v "$v" 'y'
            done
            [[ -n "${INSTALL_XRAY_CLIENT:-}" ]] || INSTALL_XRAY_CLIENT="n" ;;
    esac
    [[ -n "${RKN_BLOCK:-}" ]] || RKN_BLOCK="y"
    return 0
}

ask_kit() {
    local a
    echo "  1) Базовый: нода, сайт с сертификатом, защита сервера. Подходит большинству"
    echo "  2) Полный: ещё WARP, warp-native, Psiphon, Speedtest, свои geo-базы, форк Xray и метрики для мониторинга"
    echo "  3) Выбрать по одному"
    while true; do
        read -ep "Набор [1]: " a || a=""
        a=$(echo "$a" | tr -d '[:space:]')
        case "${a:-1}" in
            1) kit_apply base; return 0 ;;
            2) kit_apply full; return 0 ;;
            3) ask_kit_items; return 0 ;;
        esac
        ui_warn "введите 1, 2 или 3"
    done
}

# ask_yn ПЕРЕМЕННАЯ по_умолчанию "вопрос" — спрашивает, только если ещё не решено
ask_yn() {
    [[ -n "${!1:-}" ]] && return 0
    local a hint="[Y/n]"
    [[ "$2" == n ]] && hint="[y/N]"
    read -ep "$3 $hint: " a || a=""
    a=$(echo "$a" | tr -d '[:space:]')
    if [[ "${a:-$2}" =~ ^[YyДд] ]]; then printf -v "$1" 'y'; else printf -v "$1" 'n'; fi
    return 0
}

ask_kit_items() {
    ui_info "WARP, warp-native и Psiphon — дополнительные исходящие подключения для правил Xray"
    ask_yn INSTALL_WARP n "Cloudflare WARP, SOCKS5 на 127.0.0.1:$WARP_PORT?"
    ask_yn INSTALL_WARP_NATIVE n "warp-native, WARP отдельным сетевым интерфейсом?"
    ask_yn INSTALL_PSIPHON n "Psiphon, SOCKS5 на порту $PSIPHON_PORT?"
    if [[ "$INSTALL_PSIPHON" == y && -z "${PSIPHON_REGION:-}" ]]; then
        read -ep "  Страна Psiphon, две буквы (Enter — страна сервера): " PSIPHON_REGION || PSIPHON_REGION=""
        PSIPHON_REGION=$(echo "$PSIPHON_REGION" | tr -d '[:space:]' | tr 'a-z' 'A-Z')
    fi
    ui_info "без своих geo-баз и ядра нода работает на тех, что в образе remnawave/node"
    ask_yn GEODATA n "Geo-базы Loyalsoldier (понадобится блок geodata в профиле панели)?"
    ask_yn XRAY_FORK n "Отдельное ядро Xray ($XRAY_FORK_REPO $XRAY_FORK_TAG; другое — позже, меню 2 -> 30)?"
    ui_info "фильтр отбрасывает новые входящие соединения из опубликованных списков: сети сканеров и государственных организаций"
    ask_yn RKN_BLOCK y "Фильтр сетей сканеров?"
    ui_info "прокси-клиент нужен, только если с сервера не открывается api.telegram.org"
    ask_yn INSTALL_XRAY_CLIENT n "Прокси-клиент для уведомлений (конфиг из вашей подписки)?"
    ask_yn INSTALL_SPEEDTEST n "Speedtest CLI?"
    return 0
}

# Что будет сделано — одним экраном перед началом. Отказ ничего не меняет.
ask_plan() {
    [[ -n "$NONINTERACTIVE" ]] && return 0
    local extra="" a v
    for v in "INSTALL_WARP|WARP" "INSTALL_WARP_NATIVE|warp-native" "INSTALL_PSIPHON|Psiphon" "GEODATA|geo-базы" \
             "XRAY_FORK|отдельное ядро Xray" "RKN_BLOCK|фильтр сетей" "INSTALL_XRAY_CLIENT|прокси-клиент" "INSTALL_MONITOR|метрики для мониторинга" "INSTALL_SPEEDTEST|Speedtest"; do
        a="${v%%|*}"
        [[ "${!a:-}" =~ ^[Yy]$ ]] && extra+="${extra:+, }${v#*|}"
    done
    ui_title "Проверьте перед началом" "до ответа «да» на сервере ничего не меняется"
    ui_kv "нода" "${SERVER_LABEL:-—}, панель ${PANEL_IP:-—}"
    ui_kv "сайт" "${STUB_NAMES:-—}$(site_custom && echo " (свой конфиг nginx)")"
    case "$(cert_mode)" in
        letsencrypt) ui_kv "сертификат" "Let's Encrypt" ;;
        manual)      ui_kv "сертификат" "ваш файл в $NGINX_SSL" ;;
        *)           ui_kv "сертификат" "с панели (node-pull)" ;;
    esac
    ui_kv "вход по SSH" "$ADMIN_USER, порт $SSH_PORT, только по ключу; root и пароли закрыты"
    ui_kv "открытые порты" "$SSH_PORT, 80, 443; $NODE_PORT — только панели${UFW_EXTRA_PORTS:+; $UFW_EXTRA_PORTS}"
    ui_kv "дополнительно" "${extra:-ничего}"
    ui_kv "уведомления" "$([[ "${SETUP_TG:-y}" == n ]] && echo "нет" || echo "Telegram")"
    ui_warn "прежние правила ufw будут заменены, в конце понадобится перезагрузка"
    if [[ "$(cert_mode)" == letsencrypt ]]; then
        [[ -n "${SERVER_IP:-}" ]] || get_server_ip >/dev/null || true
        v=$(cert_dns_mismatch | tr '\n' ' ')
        [[ -z "$v" ]] || ui_warn "эти имена пока не указывают на $SERVER_IP: $v— без A-записи сертификат не выдадут"
    fi
    echo
    read -ep "Начать установку? [Y/n]: " a || a=""
    if [[ "$a" =~ ^[NnНн] ]]; then
        ui_info "отменено, ответы сохранены в $INSTALL_STATE"
        save_state
        return 1
    fi
    return 0
}

# --- MTU ---------------------------------------------------------------------
# auto — замерить путь и закрепить, если меньше 1500; число — закрепить его;
# off — не трогать. Вопрос не задаётся: значение берётся из файла ответов.
validate_mtu() {
    MTU_MODE=$(printf '%s' "${MTU_MODE:-auto}" | tr -d '[:space:]' | tr 'A-Z' 'a-z')
    if [[ "$MTU_MODE" =~ ^[0-9]+$ ]]; then
        (( MTU_MODE >= 1280 && MTU_MODE <= 1500 )) && return 0
        echo "  [ВНИМАНИЕ] MTU_MODE=$MTU_MODE вне 1280–1500 — замеряю сам."
        MTU_MODE="auto"
    fi
    [[ "$MTU_MODE" == "auto" || "$MTU_MODE" == "off" ]] || MTU_MODE="auto"
    return 0
}

# Проверяет, что строка — действительно публичный SSH-ключ.
# Без этой проверки опечатка или обрезанный при копировании ключ приводит к тому,
# что скрипт отключает вход по паролю и запирает сервер: ключ-то "непустой".
SSH_KEY_RE='^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521)|sk-ssh-ed25519@openssh\.com|sk-ecdsa-sha2-nistp256@openssh\.com)[[:space:]]+[A-Za-z0-9+/]+={0,3}([[:space:]].*)?$'
SSH_KEY_OPT_RE='(restrict|(no-)?(agent-forwarding|port-forwarding|pty|user-rc|X11-forwarding|touch-required)|verify-required|(from|environment|expiry-time|permitopen|permitlisten|principals|tunnel)="[^"]*")'

# Убрать пробелы, табуляции и переводы строк (в том числе из Windows) по краям
trim_ws() {
    local v="$1"
    v="${v#"${v%%[![:space:]]*}"}"
    v="${v%"${v##*[![:space:]]}"}"
    printf '%s' "$v"
    return 0
}

ssh_key_valid() {
    local key="$1"
    [[ -z "$key" ]] && return 1
    # Ровно одна строка публичного ключа. Одного ssh-keygen -l мало: он принимает
    # и приватный ключ, и строку с лишним словом впереди, а sshd её не примет.
    [[ "$key" == *$'\n'* ]] && return 1
    [[ "$key" =~ $SSH_KEY_RE ]] || return 1
    command -v ssh-keygen >/dev/null 2>&1 || return 0   # вид строки уже проверен
    local tmp; tmp=$(mktemp)
    printf '%s\n' "$key" > "$tmp"
    if ssh-keygen -l -f "$tmp" >/dev/null 2>&1; then
        rm -f "$tmp"; return 0
    fi
    rm -f "$tmp"; return 1
}

# Строка authorized_keys: ключ, перед которым могут стоять параметры sshd
# (from="…", restrict, no-pty …)
ssh_key_line_valid() {
    local line="$1"
    if [[ "$line" =~ ^$SSH_KEY_OPT_RE(,$SSH_KEY_OPT_RE)*[[:space:]]+(.+)$ ]]; then
        line="${BASH_REMATCH[${#BASH_REMATCH[@]}-1]}"
    fi
    ssh_key_valid "$line"
}

# Есть ли в authorized_keys ($1) ключ, с которым человек действительно войдёт:
# пустые и битые строки, комментарии и ключи «только одна команда» не в счёт
ssh_login_key_present() {
    local line
    [[ -s "$1" ]] || return 1
    while IFS= read -r line || [[ -n "$line" ]]; do
        line=$(trim_ws "$line")
        [[ -z "$line" || "$line" == \#* ]] && continue
        [[ "$line" == *command=\"* || "$line" == cert-authority* ]] && continue
        ssh_key_line_valid "$line" && return 0
    done < "$1"
    return 1
}

ask_ssh_key() {
    SSH_PUBLIC_KEY=$(trim_ws "${SSH_PUBLIC_KEY:-}")
    if [[ -z "${SSH_PUBLIC_KEY:-}" ]] && can_ask; then
        ui_info "после установки вход будет только по этому ключу"
        ui_info "нет ключа? на своём компьютере: ssh-keygen -t ed25519, затем скопируйте строку из файла id_ed25519.pub"
    fi
    while ! ssh_key_line_valid "$SSH_PUBLIC_KEY"; do
        if [[ -n "$SSH_PUBLIC_KEY" ]]; then
            echo -e "\e[31m[Ошибка]\e[0m Это не похоже на публичный SSH-ключ."
            echo "  Нужна одна строка целиком, например: ssh-ed25519 AAAAC3Nza... you@host"
            SSH_PUBLIC_KEY=""
        fi
        can_ask || { echo "  [СБОЙ] SSH_PUBLIC_KEY в файле ответов не задан или некорректен: нужна одна строка из файла .pub (другие ключи — в SSH_EXTRA_KEYS)"; return 1; }
        read -ep "Публичный SSH-ключ (ssh-ed25519 AAA...): " SSH_PUBLIC_KEY || return 1
        SSH_PUBLIC_KEY=$(trim_ws "$SSH_PUBLIC_KEY")
    done
    return 0
}

# Дополнительные ключи той же учётке: второй компьютер, коллега, Claude.
# Хранятся в SSH_EXTRA_KEYS по одному на строку. Основной ключ остаётся
# обязательным, эти — по желанию; спрашиваем, только если их ещё нет.
ask_extra_keys() {
    [[ -n "$NONINTERACTIVE" || -n "${SSH_EXTRA_KEYS:-}" ]] && return 0
    local k
    while true; do
        read -ep "Ещё один публичный ключ для этой учётки (Enter — не нужно): " k || k=""
        k=$(echo "$k" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
        [[ -z "$k" ]] && break
        if ssh_key_line_valid "$k"; then
            SSH_EXTRA_KEYS+="${SSH_EXTRA_KEYS:+$'\n'}$k"
            echo "  Ключ добавлен."
        else
            echo -e "\e[31m[Ошибка]\e[0m Это не похоже на публичный SSH-ключ — пропускаю."
        fi
    done
    return 0
}

# --- Версия ноды ------------------------------------------------------------
# Тег образа remnawave/node: latest или конкретная версия (3.4.3). Конкретная
# нужна, когда свежая версия что-то ломает и ноду откатывают: с latest любая
# переустановка вернула бы сломанную версию обратно.
validate_node_version() {
    REMNANODE_VERSION=$(echo "${REMNANODE_VERSION:-}" | tr -d '[:space:]')
    if [[ -n "$REMNANODE_VERSION" && ! "$REMNANODE_VERSION" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]; then
        echo "  [ВНИМАНИЕ] REMNANODE_VERSION='$REMNANODE_VERSION' — не похоже на тег образа, ставлю latest."
        REMNANODE_VERSION=""
    fi
    [[ -z "$REMNANODE_VERSION" ]] && REMNANODE_VERSION="latest"
    return 0
}

# Спрашивается при каждой интерактивной установке. Если нода уже стоит на
# закреплённой версии, она предлагается по умолчанию — чтобы Enter не отменил
# откат. На чистом сервере Enter — latest.
ask_node_version() {
    [[ -n "$NONINTERACTIVE" ]] && { validate_node_version; return 0; }
    local v def="${REMNANODE_VERSION:-latest}"
    read -ep "Версия ноды Remnawave, например 3.4.3 (Enter — $def): " v || v=""
    v=$(echo "$v" | tr -d '[:space:]')
    REMNANODE_VERSION="${v:-$def}"
    validate_node_version
    return 0
}

# --- Учётка ИИ-агента -----------------------------------------------------
# Отдельный вход для Claude и других агентов, которые ходят на сервер по MCP.
# Зачем отдельный: в уведомлении о входе видно, кто зашёл — человек или агент,
# а доступ агента можно закрыть, не трогая свою учётку.
validate_agent_params() {
    # Запасное имя не должно совпасть с админ-учёткой, если её саму назвали agent
    local fallback="claude"
    [[ "${ADMIN_USER:-}" == "claude" ]] && fallback="ai-agent"
    AGENT_USER=$(echo "${AGENT_USER:-}" | tr -d '[:space:]')
    [[ -z "$AGENT_USER" ]] && AGENT_USER="$fallback"
    if [[ ! "$AGENT_USER" =~ ^[a-z_][a-z0-9_-]*$ ]] || [[ "$AGENT_USER" == "root" ]] \
       || [[ "$AGENT_USER" == "$ADMIN_USER" ]] || (( ${#AGENT_USER} > 32 )); then
        echo "  [ВНИМАНИЕ] Некорректное AGENT_USER='$AGENT_USER' (или совпадает с админ-учёткой) — использую '$fallback'."
        AGENT_USER="$fallback"
    fi
    return 0
}

ask_agent_key() {
    [[ -n "$NONINTERACTIVE" || -n "${AGENT_SSH_KEYS:-}" ]] && return 0
    local k
    echo "  Учётка для ИИ-агентов (Claude и др. по MCP): свой ключ, sudo, в уведомлениях"
    echo "  вход подписан как вход агента. Не нужна — просто Enter."
    while true; do
        read -ep "Публичный ключ агента (Enter — не создавать): " k || k=""
        k=$(echo "$k" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
        [[ -z "$k" ]] && break
        if ssh_key_line_valid "$k"; then
            AGENT_SSH_KEYS="$k"
            # Агент часто ходит с нескольких машин (ПК, ноутбук) — у каждой свой ключ
            while true; do
                read -ep "Ещё один ключ агента, например с другого компьютера (Enter — хватит): " k || k=""
                k=$(echo "$k" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
                [[ -z "$k" ]] && break
                if ssh_key_line_valid "$k"; then
                    AGENT_SSH_KEYS+=$'\n'"$k"
                    echo "  Ключ добавлен."
                else
                    echo -e "\e[31m[Ошибка]\e[0m Это не похоже на публичный SSH-ключ — пропускаю."
                fi
            done
            read -ep "Имя учётки агента [${AGENT_USER:-claude}]: " k || k=""
            k=$(echo "$k" | tr -d '[:space:]')
            [[ -n "$k" ]] && AGENT_USER="$k"
            validate_agent_params
            break
        fi
        echo -e "\e[31m[Ошибка]\e[0m Это не похоже на публичный SSH-ключ."
    done
    return 0
}

# --- Имя админ-учётки и порт SSH -------------------------------------------
# Проверка значений, пришедших из окружения/конфига (неинтерактивный режим).
validate_ssh_params() {
    # Своих имён и портов в скрипте нет: пустое или неверное значение даёт
    # нейтральное — учётку admin и случайный высокий порт (оба видны в итоге).
    ADMIN_USER=$(echo "${ADMIN_USER:-}" | tr -d '[:space:]')
    if [[ ! "$ADMIN_USER" =~ ^[a-z_][a-z0-9_-]*$ ]] || [[ "$ADMIN_USER" == "root" ]] || (( ${#ADMIN_USER} > 32 )); then
        [[ -n "$ADMIN_USER" ]] && echo "  [ВНИМАНИЕ] Некорректное ADMIN_USER='$ADMIN_USER' — использую 'admin'."
        ADMIN_USER="admin"
    fi
    SSH_PORT=$(echo "${SSH_PORT:-}" | tr -d '[:space:]')
    if ! ssh_port_number "$SSH_PORT"; then
        [[ -n "$SSH_PORT" ]] && echo "  [ВНИМАНИЕ] Некорректный SSH_PORT='$SSH_PORT' — выбираю случайный."
        SSH_PORT=$(random_ssh_port); SSH_PORT_RANDOM="$SSH_PORT"
    elif ssh_port_reserved "$SSH_PORT" && ! ssh_port_current "$SSH_PORT"; then
        echo "  [ВНИМАНИЕ] Порт $SSH_PORT нужен самой ноде (сайт, API, WARP, Psiphon) — для SSH выбираю случайный."
        SSH_PORT=$(random_ssh_port); SSH_PORT_RANDOM="$SSH_PORT"
    fi
    return 0
}

# Число от 1 до 65535 без нулей впереди
ssh_port_number() {
    [[ "$1" =~ ^[1-9][0-9]{0,4}$ ]] && (( $1 <= 65535 )) && return 0
    return 1
}

# Порты, которые занимают службы ноды: SSH на них не встанет или помешает им
ssh_port_reserved() {
    [[ " 80 443 9100 $NODE_PORT $WARP_PORT $SELFSTEAL_PORT $PSIPHON_PORT " == *" $1 "* ]] && return 0
    return 1
}

# На этом порту sshd уже работает или настроен: переносить его без спроса нельзя
ssh_port_current() {
    sshd_listens_on "$1" && return 0
    grep -qE "^[[:space:]]*Port[[:space:]]+${1}[[:space:]]*$" "$SSHD_MAIN" "$SSH_HARDEN_FILE" 2>/dev/null && return 0
    return 1
}

# Случайный порт SSH из 20000–59999, не совпадающий с портами ноды
random_ssh_port() {
    local p
    while true; do
        p=$(( 20000 + RANDOM % 40000 ))
        ssh_port_reserved "$p" || break
    done
    echo "$p"
    return 0
}

ask_admin_user() {
    local input yn
    while true; do
        read -ep "Имя администраторской учётки [$ADMIN_USER]: " input
        input=$(echo "$input" | tr -d '[:space:]')
        [[ -z "$input" ]] && break                      # Enter — оставить как есть
        if [[ ! "$input" =~ ^[a-z_][a-z0-9_-]*$ ]] || (( ${#input} > 32 )); then
            echo -e "\e[31m[Ошибка]\e[0m Строчные латинские буквы, цифры, _ и -; первым символом буква или _ (до 32 символов)."
            continue
        fi
        if [[ "$input" == "root" ]]; then
            echo -e "\e[31m[Ошибка]\e[0m root не подходит — скрипт как раз закрывает вход под root."
            continue
        fi
        if id "$input" &>/dev/null; then
            read -ep "  Пользователь '$input' в системе уже есть. Использовать его (добавлю ключ и sudo)? [y/N]: " yn
            [[ "$yn" =~ ^[Yy]$ ]] || continue
        fi
        ADMIN_USER="$input"
        break
    done
    return 0
}

ask_ssh_port() {
    local input
    while true; do
        read -ep "Порт SSH [$SSH_PORT]: " input
        input=$(echo "$input" | tr -d '[:space:]')
        [[ -z "$input" ]] && break                      # Enter — оставить как есть
        if ! ssh_port_number "$input"; then
            echo -e "\e[31m[Ошибка]\e[0m Порт — целое число от 1 до 65535."
            continue
        fi
        if ssh_port_reserved "$input"; then
            echo -e "\e[31m[Ошибка]\e[0m Порт $input нужен ноде: 80/443 — веб, 9100 — метрики, $NODE_PORT — API ноды, $WARP_PORT — WARP, $SELFSTEAL_PORT — self-steal, $PSIPHON_PORT — Psiphon."
            continue
        fi
        if (( input < 1024 )) && [[ "$input" != "22" ]]; then
            echo -e "\e[33m[Внимание]\e[0m $input — системный порт (<1024), его могут занять другие сервисы."
        fi
        if [[ "$input" != "22" ]] && ss -H -ltn 2>/dev/null | awk '{print $4}' | sed 's/.*://' | grep -qx "$input"; then
            echo -e "\e[33m[Внимание]\e[0m Порт $input уже кто-то слушает. Если это не ваш sshd — SSH не поднимется."
        fi
        SSH_PORT="$input"
        break
    done
    return 0
}

ask_admin_password() {
    local p1 p2 yn
    # Если учётка уже есть, решение про пароль принимаем СЕЙЧАС, а не во время
    # установки: иначе скрипт замрёт с вопросом посреди работ.
    if id "$ADMIN_USER" &>/dev/null; then
        echo "  Пользователь $ADMIN_USER уже существует."
        read -ep "  Сменить ему пароль? [y/N]: " yn
        if [[ ! "$yn" =~ ^[Yy]$ ]]; then
            ADMIN_PASS=""; ADMIN_PASS_SOURCE="kept"
            echo "  Пароль останется прежним."
            return 0
        fi
        ADMIN_PASS_RESET=1
    fi
    while true; do
        read -s -p "Пароль для учётки $ADMIN_USER (Enter — сгенерировать случайный): " p1; echo
        if [[ -z "$p1" ]]; then
            ADMIN_PASS=""; ADMIN_PASS_SOURCE="generated"
            echo "  Пароль будет сгенерирован и показан в итоговом отчёте."
            return 0
        fi
        if (( ${#p1} < 8 )); then
            echo -e "\e[31m[Ошибка]\e[0m Минимум 8 символов."
            continue
        fi
        read -s -p "Повторите пароль: " p2; echo
        if [[ "$p1" != "$p2" ]]; then
            echo -e "\e[31m[Ошибка]\e[0m Пароли не совпали, ещё раз."
            continue
        fi
        ADMIN_PASS="$p1"; ADMIN_PASS_SOURCE="manual"
        break
    done
}

# Спрашивает параметры один раз за запуск; в неинтерактиве только проверяет.
ask_ssh_params() {
    [[ -n "$SSH_PARAMS_ASKED" ]] && return 0
    if [[ -z "$NONINTERACTIVE" ]]; then
        validate_ssh_params
        echo "Enter — оставить значение, указанное в квадратных скобках."
        ask_admin_user
        ask_admin_password
        ask_ssh_port
    else
        [[ -n "$ADMIN_PASS" ]] && ADMIN_PASS_SOURCE="manual" || ADMIN_PASS_SOURCE="generated"
        # Файл ответов без учётки или порта: спросить их в терминале
        if can_ask && [[ -n "${ASK_ADMIN_USER:-}${ASK_SSH_PORT:-}" ]]; then
            validate_ssh_params
            echo "В файле ответов нет учётки или порта SSH. Enter — значение в квадратных скобках."
            [[ -n "${ASK_ADMIN_USER:-}" ]] && ask_admin_user
            [[ -n "${ASK_SSH_PORT:-}" ]] && ask_ssh_port
        fi
    fi
    validate_ssh_params
    if [[ "$(cert_mode)" == panel && -z "${PANEL_SSH_PORT:-}" ]]; then
        # Порт ноды — подсказка, только если его выбрал человек: случайный порт
        # этой ноды к панели отношения не имеет
        local pp="" pdef="$SSH_PORT"
        [[ "$SSH_PORT" == "${SSH_PORT_RANDOM:-}" ]] && pdef=22
        if can_ask; then
            read -ep "Порт SSH панели (для node-pull) [$pdef]: " pp || pp=""
            pp=$(echo "$pp" | tr -d '[:space:]')
        fi
        if ssh_port_number "$pp"; then PANEL_SSH_PORT="$pp"; else PANEL_SSH_PORT="$pdef"; fi
    fi
    SSH_PARAMS_ASKED=1
}

# ВАЖНО: заканчивается явным "return 0".
# Без него последняя строка ([[ -z ... ]] без совпадения) вернула бы 1,
# и вызов "[[ ... ]] && ask_telegram" убивал бы весь скрипт из-за set -e.
ask_telegram() {
    [[ -n "$TG_ASKED" || -n "$NONINTERACTIVE" ]] && return 0
    # Сюда попадают, когда уведомления нужны: отказаться от них можно только
    # явным «n» в установке. Пустой ответ не принимается — так нода однажды и
    # осталась без уведомлений.
    # Ввода нет (конец stdin) — выходим, а не крутимся в цикле вечно
    ui_info "токен выдаёт @BotFather; бота нужно добавить в чат, куда писать"
    while [[ -z "$TG_BOT_TOKEN" ]]; do read -ep "Telegram BOT_TOKEN: " TG_BOT_TOKEN || return 0; done
    while [[ -z "$TG_CHAT_ID" ]];   do read -ep "Telegram CHAT_ID (супергруппа: начинается с -100): " TG_CHAT_ID || return 0; done
    [[ -z "$TG_TOPIC_ID" ]]  && read -ep "Topic ID темы супергруппы (Enter — если без топиков): " TG_TOPIC_ID
    # Прокси нужен, если сервер не достаёт api.telegram.org напрямую.
    # Спрашиваем здесь, а не в момент установки: все вопросы должны быть заданы заранее.
    if [[ -z "$TG_PROXY" ]]; then
        echo "  Если с сервера не открывается api.telegram.org, укажите прокси."
        echo "  Формат: socks5h://127.0.0.1:10808 или http://host:port. Enter — без прокси."
        read -ep "Прокси для Telegram: " TG_PROXY
    fi
    TG_ASKED=1
    return 0
}

# Ссылка подписки для xray-клиента (ключ сервисного пользователя,
# у которого есть доступ к нужным хостам). Проверяется только вид: https://…
ask_xray_sub() {
    XRAY_SUB_URL=$(printf '%s' "${XRAY_SUB_URL:-}" | tr -d '[:space:]')
    while [[ ! "$XRAY_SUB_URL" =~ ^https://[^/]+/.+ ]]; do
        can_ask || { echo "  [СБОЙ] XRAY_SUB_URL в конфиге не задан или некорректен"; return 1; }
        echo "  Ссылка подписки сервисного пользователя:"
        read -ep "  https://…: " XRAY_SUB_URL || return 1
        XRAY_SUB_URL=$(printf '%s' "$XRAY_SUB_URL" | tr -d '[:space:]')
    done
    return 0
}
