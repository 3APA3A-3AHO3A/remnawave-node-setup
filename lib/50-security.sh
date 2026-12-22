# ##########################################################################
#  БЕЗОПАСНОСТЬ
#  Пользователь, харденинг SSH, фаервол, fail2ban
# ##########################################################################

# ##########################################################################
#  КОМПОНЕНТЫ  (тяжёлый вывод уходит в $SETUP_LOG, на экране — только шаги)
# ##########################################################################
# Дописать ключ $2 в authorized_keys $1 отдельной строкой. Файл мог кончаться
# без перевода строки — тогда ключ приклеился бы к предыдущему и не работал.
key_append() {
    touch "$1" || return 1
    grep -qxF -- "$2" "$1" && return 0
    if [[ -s "$1" && -n "$(tail -c1 "$1")" ]]; then echo >> "$1"; fi
    printf '%s\n' "$2" >> "$1"
    grep -qxF -- "$2" "$1"
}

comp_user() {
    if [[ -z "$SSH_PUBLIC_KEY" && -n "$NONINTERACTIVE" ]]; then
        echo "  [СБОЙ] SSH_PUBLIC_KEY не задан в конфиге"; return 1
    fi
    ask_ssh_params
    # Без рабочего ключа дальше нельзя: вход по паролю скоро закроется
    ask_ssh_key || return 1
    echo ">>> Пользователь $ADMIN_USER..."
    if ! id "$ADMIN_USER" &>/dev/null; then
        adduser --disabled-password --gecos "" "$ADMIN_USER"
        if [[ -z "$ADMIN_PASS" ]]; then
            ADMIN_PASS=$(openssl rand -base64 18); ADMIN_PASS_SOURCE="generated"
        fi
        echo "$ADMIN_USER:$ADMIN_PASS" | chpasswd
        # Сам пароль сюда не печатаем: вывод шага целиком уходит в журнал
        # установки. Он показывается один раз — в итоге на экране.
        [[ "$ADMIN_PASS_SOURCE" == "generated" ]] && \
            echo "  Пароль $ADMIN_USER сгенерирован — покажу один раз на экране."
    else
        # Согласие на смену пароля уже получено в ask_admin_password
        if [[ -n "${ADMIN_PASS_RESET:-}" && "$ADMIN_PASS_SOURCE" == "generated" ]]; then
            ADMIN_PASS=$(openssl rand -base64 18)
            echo "$ADMIN_USER:$ADMIN_PASS" | chpasswd
            echo "  Новый пароль $ADMIN_USER сгенерирован — покажу один раз на экране."
        elif [[ "$ADMIN_PASS_SOURCE" == "manual" && -n "$ADMIN_PASS" ]]; then
            echo "$ADMIN_USER:$ADMIN_PASS" | chpasswd
            echo "  Пароль пользователя $ADMIN_USER изменён."
        else
            ADMIN_PASS=""; ADMIN_PASS_SOURCE="kept"
            echo "  Пользователь $ADMIN_USER уже существует — пароль не трогаю."
        fi
    fi
    ADMIN_PASS_RESET=""
    usermod -aG sudo "$ADMIN_USER"

    echo "$ADMIN_USER ALL=(ALL) NOPASSWD:ALL" > "/etc/sudoers.d/90-$ADMIN_USER"
    chmod 440 "/etc/sudoers.d/90-$ADMIN_USER"
    if ! visudo -c >/dev/null 2>>"$SETUP_LOG"; then
        # Битый sudoers.d ломает sudo целиком, а следом comp_ssh закроет вход под root
        echo "  [СБОЙ] sudoers не проходит проверку — убираю свой файл"
        rm -f "/etc/sudoers.d/90-$ADMIN_USER"
        return 1
    fi

    local H; H=$(getent passwd "$ADMIN_USER" | cut -d: -f6)
    install -d -m 700 -o "$ADMIN_USER" -g "$ADMIN_USER" "$H/.ssh"
    if ! key_append "$H/.ssh/authorized_keys" "$SSH_PUBLIC_KEY"; then
        echo "  [СБОЙ] ключ не записался в $H/.ssh/authorized_keys"
        return 1
    fi
    chmod 600 "$H/.ssh/authorized_keys"
    chown -R "$ADMIN_USER:$ADMIN_USER" "$H/.ssh"
    # Дополнительные ключи. Кривой пропускаем с предупреждением, а не роняем
    # установку: вход уже обеспечен основным ключом.
    [[ -n "${SSH_EXTRA_KEYS:-}" ]] && { add_keys_to_user "$ADMIN_USER" "$SSH_EXTRA_KEYS" || true; }

    ssh_login_key_present "$H/.ssh/authorized_keys" || { echo "  [СБОЙ] в authorized_keys нет рабочего ключа"; return 1; }
    echo "Пользователь готов."
    return 0
}

sshd_listens_on() {
    grep -qx "$1" <<< "$(sshd_ports)"
}

ssh_daemon_active() {
    systemctl is-active --quiet ssh 2>/dev/null && return 0
    systemctl is-active --quiet sshd 2>/dev/null && return 0
    systemctl is-active --quiet ssh.socket 2>/dev/null && return 0
    return 1
}

# sshd применяет ПЕРВОЕ встреченное значение директивы. Если выше строки
# Include в основном sshd_config уже стоит PermitRootLogin yes (так делают
# образы некоторых хостеров), наш файл харденинга лежит ниже и проигрывает:
# порт меняется, а root и пароли остаются открытыми. Такие строки гасим.
ssh_neutralize_conflicts() {
    local inc_line conflicts n
    inc_line=$(grep -nE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config\.d/\*\.conf' \
               "$SSHD_MAIN" 2>/dev/null | head -1 | cut -d: -f1)
    [[ -z "$inc_line" ]] && return 0
    conflicts=$(awk -v n="$inc_line" \
        'NR<n && /^[[:space:]]*(PermitRootLogin|PubkeyAuthentication|PasswordAuthentication|KbdInteractiveAuthentication|ChallengeResponseAuthentication)[[:space:]]/ {print NR}' \
        "$SSHD_MAIN" 2>/dev/null)
    if [[ -n "$conflicts" ]]; then
        cp -a "$SSHD_MAIN" "$SSHD_MAIN.bak.$(date +%Y%m%d%H%M%S)"
        for n in $conflicts; do
            sed -i "${n}s|^|# отключено харденингом remnawave-node-setup: |" "$SSHD_MAIN"
        done
        echo "  Выше Include нашлись строки, перебивавшие харденинг — закомментированы (строки: $(echo $conflicts | tr '\n' ' '))"
    fi

    # Дроп-ины читаются по алфавиту, и тот же принцип «первое значение
    # побеждает» действует между ними. Наш файл называется 01-hardening.conf,
    # значит всё, что сортируется раньше (00-*.conf и подобное), перебивает его.
    local f base
    for f in "$(dirname "$SSH_HARDEN_FILE")"/*.conf; do
        [[ -e "$f" ]] || continue
        base=$(basename "$f")
        [[ "$base" < "$(basename "$SSH_HARDEN_FILE")" ]] || continue
        grep -qE '^[[:space:]]*(PermitRootLogin|PubkeyAuthentication|PasswordAuthentication|KbdInteractiveAuthentication|ChallengeResponseAuthentication)[[:space:]]' "$f" || continue
        cp -a "$f" "$f.bak.$(date +%Y%m%d%H%M%S)"
        sed -i -E 's|^([[:space:]]*(PermitRootLogin\|PubkeyAuthentication\|PasswordAuthentication\|KbdInteractiveAuthentication\|ChallengeResponseAuthentication)[[:space:]])|# отключено харденингом remnawave-node-setup: \1|' "$f"
        echo "  $base читается раньше нашего файла и перебивал харденинг — строки закомментированы"
    done
    return 0
}

# Файл харденинга — общий образец нод. Port пишем, только если его
# не задаёт основной sshd_config: Port в sshd не «первый побеждает», а
# накапливается — два одинаковых Port дают «Address already in use», и sshd
# не поднимается. Отдельной функцией, чтобы тесты проверяли текст.
ssh_harden_render() {
    echo "# Общий образец для нод (remnawave-node-setup). Файл 00- читается первым и имеет приоритет"
    if ! grep -qE "^[[:space:]]*Port[[:space:]]+${SSH_PORT}[[:space:]]*$" "$SSHD_MAIN" 2>/dev/null; then
        echo "Port $SSH_PORT"
    fi
    cat <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
X11Forwarding no
LogLevel VERBOSE
AllowAgentForwarding no
AllowTcpForwarding no
EOF
    return 0
}

# Port в основном sshd_config, отличный от нашего, гасим: иначе sshd слушал бы
# и его (Port накапливается), и порт 22 оставался бы открыт для перебора.
# Тот же порт оставляем — тогда его не пишет наш файл.
ssh_main_port_fix() {
    local bad
    bad=$(grep -nE '^[[:space:]]*Port[[:space:]]+[0-9]+' "$SSHD_MAIN" 2>/dev/null \
          | grep -vE "Port[[:space:]]+${SSH_PORT}[[:space:]]*$" | cut -d: -f1)
    [[ -z "$bad" ]] && return 0
    cp -a "$SSHD_MAIN" "$SSHD_MAIN.bak.$(date +%Y%m%d%H%M%S)"
    local n
    for n in $bad; do
        sed -i "${n}s|^|# отключено харденингом remnawave-node-setup: |" "$SSHD_MAIN"
    done
    echo "  В sshd_config был другой Port — закомментирован (бэкап рядом)."
    return 0
}

# Кто, кроме sshd, уже слушает порт $1 (пусто — свободен или занят самим sshd)
ssh_port_foreign() {
    # systemd здесь — чужой, если это не порт ssh.socket
    ss -H -ltnp 2>/dev/null | awk -v p="$1" -v own="$(sshd_listens_on "$1" && echo 1)" '
        { n = split($4, a, ":") }
        a[n] == p && $0 !~ /"sshd"/ && !(own && /"systemd"/) { print ($6 == "" ? "неизвестный процесс" : $6); exit }'
    return 0
}

# Снимок настроек sshd перед правкой. Откат по нему возвращает всё как было:
# и прежний файл харденинга, и строки, которые правка закомментировала.
ssh_snapshot() {
    SSH_SNAP=$(mktemp -d) || return 1
    cp -a "$SSHD_MAIN" "$SSH_SNAP/main" || return 1
    mkdir -p "$SSH_SNAP/d" "$(dirname "$SSH_HARDEN_FILE")" || return 1
    cp -a "$(dirname "$SSH_HARDEN_FILE")/." "$SSH_SNAP/d/" || return 1
    systemctl is-enabled --quiet ssh.socket 2>/dev/null && touch "$SSH_SNAP/socket"
    systemctl is-enabled --quiet ssh.service 2>/dev/null && touch "$SSH_SNAP/service"
    return 0
}

ssh_snapshot_drop() {
    [[ -n "${SSH_SNAP:-}" ]] && rm -rf "$SSH_SNAP"
    SSH_SNAP=""
    return 0
}

# Вернуть прежние файлы; с «restart» — ещё и поднять sshd на прежнем порту
ssh_rollback() {
    local d; d=$(dirname "$SSH_HARDEN_FILE")
    SSH_HARDENED=""; SSH_PENDING_REBOOT=""
    cp -a "$SSH_SNAP/main" "$SSHD_MAIN"
    find "$d" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
    cp -a "$SSH_SNAP/d/." "$d/"
    if [[ "${1:-}" == restart ]]; then
        systemctl daemon-reload >>"$SETUP_LOG" 2>&1 || true
        if [[ -e "$SSH_SNAP/socket" ]]; then
            [[ -e "$SSH_SNAP/service" ]] || systemctl disable ssh >>"$SETUP_LOG" 2>&1 || true
            systemctl stop ssh >>"$SETUP_LOG" 2>&1 || true
            systemctl enable --now ssh.socket >>"$SETUP_LOG" 2>&1 || true
        else
            systemctl restart ssh >>"$SETUP_LOG" 2>&1 || systemctl restart sshd >>"$SETUP_LOG" 2>&1 || true
        fi
    fi
    # Правило, которое добавили ради нового порта, тоже убираем
    if [[ -n "${SSH_UFW_ADDED:-}" ]]; then
        ufw delete allow "$SSH_PORT/tcp" >>"$SETUP_LOG" 2>&1 || true
        SSH_UFW_ADDED=""
    fi
    ssh_snapshot_drop
    echo "         Прежние настройки SSH возвращены."
    return 0
}

# Открыт ли порт $1 всем. Правило только для одного адреса не в счёт
ufw_port_open() {
    [[ -n "$(ufw_port_rules "$1")" ]] && return 0
    return 1
}

# Правила ufw, которые открывают TCP-порт $1 всем: «allow 22/tcp», «limit OpenSSH»
ufw_port_rules() {
    awk -v p="$1" '
        $3 == "Anywhere" && ($2 == "ALLOW" || $2 == "LIMIT") &&
        ($1 == p "/tcp" || $1 == p || ($1 == "OpenSSH" && p == 22)) { print tolower($2), $1 }' \
        <<< "$(LC_ALL=C ufw status 2>/dev/null || true)"
    return 0
}

# Новый порт открываем в фаерволе ДО перезапуска sshd: наоборот — и сервер
# слушал бы порт, до которого снаружи не дойти
ssh_ufw_open() {
    SSH_UFW_ADDED=""
    ufw_active || return 0
    ufw_port_open "$SSH_PORT" && return 0
    if ! ufw allow "$SSH_PORT/tcp" comment 'SSH' >>"$SETUP_LOG" 2>&1 || ! ufw_port_open "$SSH_PORT"; then
        echo "  [СБОЙ] порт $SSH_PORT не открылся в ufw — SSH не трогаю (см. $SETUP_LOG)"
        return 1
    fi
    SSH_UFW_ADDED=1
    echo "  Порт $SSH_PORT открыт в ufw."
    return 0
}

# Порт в джейле sshd: иначе fail2ban банил бы на старом порту
ssh_fail2ban_port() {
    [[ -f "$FAIL2BAN_JAIL" ]] || return 0
    if ! grep -q 'Общий образец для нод' "$FAIL2BAN_JAIL"; then
        [[ -n "${RH_FULL_INSTALL:-}" ]] || echo "  [ВНИМАНИЕ] $FAIL2BAN_JAIL не наш — проверьте в нём порт sshd (нужен $SSH_PORT)"
        return 0
    fi
    grep -qE "^port[[:space:]]*=[[:space:]]*${SSH_PORT}[[:space:]]*$" "$FAIL2BAN_JAIL" && return 0
    sed -i -E "/^\[sshd\]/,/^\[/ s/^(port[[:space:]]*=[[:space:]]*).*/\1$SSH_PORT/" "$FAIL2BAN_JAIL"
    if systemctl restart fail2ban >>"$SETUP_LOG" 2>&1; then
        echo "  fail2ban следит за портом $SSH_PORT."
    else
        echo "  [ВНИМАНИЕ] fail2ban не перезапустился — меню, пункт 2 -> 12"
    fi
    return 0
}

# Почему учётка $1 не войдёт по ключу при нынешних файлах sshd. Пусто — войдёт.
# Харденинг закрывает пароли и root, поэтому запрет, оставшийся в чужих
# настройках (AllowUsers, другой файл ключей), означал бы потерю сервера.
ssh_login_blocker() {
    local user="$1" eff home shell v g ok addr laddr groups spec
    IFS=: read -r _ _ _ _ _ home shell <<< "$(getent passwd "$user" 2>/dev/null)"
    case "$shell" in */nologin|*/false) echo "у учётки оболочка $shell"; return 0 ;; esac
    # Откуда и куда человек подключён сейчас: правила бывают с адресами. sudo
    # убирает SSH_CONNECTION — тогда смотрим открытые соединения sshd
    read -r addr laddr <<< "$(ssh_client_addr)"
    # -C: с учётом блоков Match для этой учётки
    spec="user=$user,host=${addr:-192.0.2.1},addr=${addr:-192.0.2.1},lport=$SSH_PORT"
    [[ -n "$laddr" ]] && spec+=",laddr=$laddr"
    eff=$(sshd -T -C "$spec" 2>/dev/null || sshd -T 2>/dev/null || true)
    vals() { awk -v k="$1" '$1 == k { $1 = ""; print }' <<< "$eff"; }

    [[ "$(vals pubkeyauthentication | tr -d ' ')" == no ]] && { echo "PubkeyAuthentication no"; return 0; }
    v=$(vals authenticationmethods)
    if [[ -n "${v// /}" && "$v" != *" any"* ]] && ! tr ' ' '\n' <<< "$v" | grep -qx publickey; then
        echo "AuthenticationMethods$v"; return 0
    fi
    v=$(vals authorizedkeysfile)
    if [[ -n "${v// /}" ]]; then
        ok=""
        for g in $v; do
            g="${g//%h/$home}"; g="${g//%u/$user}"
            [[ "$g" == .ssh/authorized_keys || "$g" == "$home/.ssh/authorized_keys" ]] && ok=1
        done
        [[ -n "$ok" ]] || { echo "AuthorizedKeysFile$v — ключ лежит в $home/.ssh/authorized_keys"; return 0; }
    fi

    groups=$(id -nG "$user" 2>/dev/null || true)
    ssh_list_has deny "$addr" "$(vals denyusers)" "$user" && { echo "DenyUsers$(vals denyusers | tr -d '\n')"; return 0; }
    ssh_list_has deny "$addr" "$(vals denygroups)" $groups && { echo "DenyGroups$(vals denygroups | tr -d '\n')"; return 0; }
    v=$(vals allowusers)
    [[ -n "$v" ]] && ! ssh_list_has allow "$addr" "$v" "$user" && { echo "AllowUsers$(tr -d '\n' <<< "$v") — добавьте $user"; return 0; }
    v=$(vals allowgroups)
    [[ -n "$v" ]] && ! ssh_list_has allow "$addr" "$v" $groups && { echo "AllowGroups$(tr -d '\n' <<< "$v") — добавьте группу учётки $user"; return 0; }
    return 0
}

# «адрес клиента<пробел>адрес сервера» текущего входа по SSH; пусто — не узнать
ssh_client_addr() {
    if [[ -n "${SSH_CONNECTION:-}" ]]; then
        awk '{print $1, $3}' <<< "$SSH_CONNECTION"
        return 0
    fi
    ss -Htnp state established 2>/dev/null | awk '/"sshd/ {
        c = $4; s = $3
        sub(/:[0-9]+$/, "", c); sub(/:[0-9]+$/, "", s); gsub(/[][]|::ffff:/, "", c); gsub(/[][]|::ffff:/, "", s)
        print c, s; exit }' || true
    return 0
}

# Есть ли в списке sshd хоть одно из имён: $1 — allow|deny, $2 — адрес клиента
# (может быть пуст), $3 — шаблоны, $4… — имена. Шаблон «имя@адрес» с адресом,
# который не сравнить (подсеть или клиент неизвестен), в разрешающем списке
# засчитываем, в запрещающем — нет: напрасный отказ не лучше.
ssh_list_has() {
    local mode="$1" addr="$2" pats="$3" pat name host; shift 3
    local -a list
    read -r -d '' -a list <<< "$pats" || true
    for pat in "${list[@]}"; do
        for name in "$@"; do
            # shellcheck disable=SC2053
            [[ "$name" == ${pat%%@*} ]] || continue
            [[ "$pat" == *@* ]] || return 0
            host="${pat#*@}"
            if [[ -z "$addr" || "$host" == */* ]]; then
                [[ "$mode" == allow ]] && return 0
                continue
            fi
            # shellcheck disable=SC2053
            [[ "$addr" == $host ]] && return 0
        done
    done
    return 1
}

comp_ssh() {
    ask_ssh_params
    SSH_HARDENED=""
    echo ">>> Харденинг SSH: порт $SSH_PORT, root закрыт..."
    local H; H=$(getent passwd "$ADMIN_USER" 2>/dev/null | cut -d: -f6)
    # При полной установке нужен именно тот ключ, что дал человек: прежний в
    # файле может быть чужим
    if [[ -z "$H" ]] || ! ssh_login_key_present "$H/.ssh/authorized_keys" \
       || { [[ -n "${RH_FULL_INSTALL:-}" && -n "${SSH_PUBLIC_KEY:-}" ]] && ! grep -qxF -- "$SSH_PUBLIC_KEY" "$H/.ssh/authorized_keys"; }; then
        echo "  [СБОЙ] У $ADMIN_USER нет рабочего SSH-ключа — харденинг отменён, иначе потеряете доступ."
        return 1
    fi
    local busy old_ports
    busy=$(ssh_port_foreign "$SSH_PORT")
    if [[ -n "$busy" ]]; then
        echo "  [СБОЙ] порт $SSH_PORT уже занят: $busy. SSH не тронут — выберите другой порт."
        return 1
    fi
    sshd_rundir
    old_ports=$(sshd -T 2>/dev/null | awk '/^port /{print $2}' || true)
    ssh_snapshot || { echo "  [СБОЙ] не сохранить копию настроек sshd — SSH не трогаю"; ssh_snapshot_drop; return 1; }
    ssh_ufw_open || { ssh_snapshot_drop; return 1; }

    # Без этой строки основной sshd_config вообще не читает каталог sshd_config.d:
    # наш файл лёг бы «в стол», sshd -t прошёл бы, а порт и root остались бы прежними.
    if ! grep -qE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config\.d/\*\.conf' "$SSHD_MAIN"; then
        echo "  В sshd_config нет Include для sshd_config.d — добавляю первой строкой (бэкап рядом)."
        cp -a "$SSHD_MAIN" "$SSHD_MAIN.bak.$(date +%Y%m%d%H%M%S)"
        sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' "$SSHD_MAIN"
    fi

    local d; d=$(dirname "$SSH_HARDEN_FILE")
    ssh_main_port_fix
    ssh_harden_render > "$SSH_HARDEN_FILE"
    chmod 644 "$SSH_HARDEN_FILE"
    # Облачные образы включают вход по паролю своими дроп-инами. Наш файл сортируется
    # первым и всё равно выигрывает, но глушим и их — на случай нестандартных имён.
    sed -i 's/^PasswordAuthentication/#PasswordAuthentication/' \
        "$d"/*cloudimg*.conf "$d"/*cloud-init*.conf 2>/dev/null || true

    ssh_neutralize_conflicts

    if ! sshd -t; then
        echo "  [СБОЙ] sshd -t не прошёл, sshd не перезапускал"
        ssh_rollback
        return 1
    fi

    # Что sshd возьмёт из файлов при следующем старте. Проверяем до перезапуска:
    # если харденинг перебит чужим файлом, работающий sshd не трогаем вовсе.
    local eff eff_root eff_pass
    eff=$(sshd -T 2>/dev/null || true)
    if ! grep -qx "port $SSH_PORT" <<< "$eff"; then
        echo "  [СБОЙ] sshd не видит порт $SSH_PORT в своём конфиге — файл харденинга не читается."
        ssh_rollback
        return 1
    fi
    if ! grep -qE "^listenaddress .*:$SSH_PORT( |$)" <<< "$eff"; then
        echo "  [СБОЙ] порт задан в ListenAddress и перебивает Port: $(awk '/^listenaddress /{print $2}' <<< "$eff" | tr '\n' ' ')"
        echo "         Уберите порт из ListenAddress в $SSHD_MAIN или в $d и повторите."
        ssh_rollback
        return 1
    fi
    eff_root=$(awk '/^permitrootlogin /{print $2}' <<< "$eff")
    eff_pass=$(awk '/^passwordauthentication /{print $2}' <<< "$eff")
    if [[ "$eff_root" != "no" || "$eff_pass" != "no" ]]; then
        echo "  [СБОЙ] харденинг перебит другими настройками: root=$eff_root, пароли=$eff_pass"
        echo "         кто задаёт эти значения:"
        grep -rniE '^[[:space:]]*(PermitRootLogin|PasswordAuthentication)' \
            "$SSHD_MAIN" "$d" 2>/dev/null | head -5 | sed 's/^/           /' || true
        ssh_rollback
        return 1
    fi

    local why; why=$(ssh_login_blocker "$ADMIN_USER")
    if [[ -n "$why" ]]; then
        echo "  [СБОЙ] $ADMIN_USER не сможет войти по ключу: $why"
        echo "         Поправьте это в $SSHD_MAIN или в $d и повторите."
        ssh_rollback
        return 1
    fi

    # Socket-активация (Ubuntu 22.10+): порт держит systemd через ssh.socket,
    # sshd его вообще не открывает, и строка Port в конфиге игнорируется.
    if systemctl cat ssh.socket >/dev/null 2>&1; then
        systemctl disable --now ssh.socket >>"$SETUP_LOG" 2>&1 || true
    fi
    systemctl enable ssh >>"$SETUP_LOG" 2>&1 || systemctl enable sshd >>"$SETUP_LOG" 2>&1 || true
    # Именно restart: "enable --now" НЕ перезапускает уже запущенный демон,
    # поэтому старый порт продолжал жить до перезагрузки.
    systemctl restart ssh >>"$SETUP_LOG" 2>&1 || systemctl restart sshd >>"$SETUP_LOG" 2>&1 || true

    # Проверяем фактом, а не надеждой. Важно: «порт кем-то занят» — это НЕ успех.
    # Если на порту сидит чужой сервис, а sshd не поднялся, старый доступ уже закрыт.
    local i ok=""
    for i in $(seq 1 10); do
        ui_step_status "SSH: жду порт $SSH_PORT ($i/10)"
        if sshd_listens_on "$SSH_PORT"; then ok=1; break; fi
        sleep 1
    done

    # Демон не работает вообще — это авария, откатываемся немедленно
    if ! ssh_daemon_active || [[ -z "$(sshd_ports)" ]]; then
        echo "  [СБОЙ] sshd не поднялся после перезапуска (см. $SETUP_LOG)."
        ssh_rollback restart
        return 1
    fi

    SSH_HARDENED=1
    ssh_snapshot_drop
    ssh_fail2ban_port
    if [[ -n "$ok" ]]; then
        SSH_PENDING_REBOOT=""
        echo "  Проверено: sshd слушает порт $SSH_PORT, root и вход по паролю закрыты."
    else
        # Конфиг принят, но демон не перебиндился. Не откатываем — применится на ребуте,
        # а UFW оставит открытым и старый порт, чтобы не потерять доступ.
        SSH_PENDING_REBOOT=1
        echo "  [ВНИМАНИЕ] sshd принял конфиг (sshd -T показывает порт $SSH_PORT), но пока слушает старый порт."
        echo "             Новый порт заработает после перезагрузки. Старый порт останется открыт в UFW."
    fi

    # При полной установке правила ufw пишутся заново следующим шагом; из меню
    # старый порт закрывает человек — после того как проверит вход на новом
    local p r rules
    if [[ -z "${RH_FULL_INSTALL:-}" ]] && ufw_active; then
        for p in $old_ports; do
            [[ "$p" == "$SSH_PORT" ]] && continue
            rules=$(ufw_port_rules "$p")
            [[ -n "$rules" ]] || continue
            echo "  Прежний порт $p в ufw пока открыт. Не закрывая это окно, проверьте вход:"
            echo "      ssh -p $SSH_PORT $ADMIN_USER@${SERVER_IP:-IP_СЕРВЕРА}"
            echo "  Вошли — закройте старый:"
            while IFS= read -r r; do echo "      sudo ufw delete $r"; done <<< "$rules"
        done
    fi
    return 0
}

# Одно правило ufw; неудачные копятся в UFW_FAILED
ufw_try() {
    ufw "$@" >>"$SETUP_LOG" 2>&1 && return 0
    UFW_FAILED+="${UFW_FAILED:+; }$*"
    return 1
}

# Правила, которых установщик не создавал: сброс удалит их безвозвратно
ufw_foreign_rules() {
    ufw show added 2>/dev/null | grep -E '^ufw ' \
        | grep -vE "comment '(SSH|HTTP|HTTPS|QUIC / Hysteria2|API panel|node_exporter|extra)'" || true
    return 0
}

comp_ufw() {
    ask_panel_ip
    ask_monitor_ip || return 1
    # node_exporter (графики сервера в Grafana) — только для сервера мониторинга
    local mon="${MONITOR_IP:-$PANEL_IP}"
    [[ "$mon" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || mon="$PANEL_IP"
    echo ">>> Настройка UFW..."
    # Открываем целевой порт + все, на которых SSH может быть прямо сейчас.
    # Иначе при отложенном применении порта фаервол запер бы нас снаружи.
    local ssh_ports p
    ssh_ports="$SSH_PORT"                                       # куда переезжаем
    for p in $(sshd -T 2>/dev/null | awk '/^port /{print $2}'); do ssh_ports+=" $p"; done
    for p in $(sshd_ports public); do ssh_ports+=" $p"; done   # где sshd сидит прямо сейчас
    ssh_ports=$(printf '%s\n' $ssh_ports | sort -un)
    UFW_SSH_PORTS=""
    for p in $ssh_ports; do UFW_SSH_PORTS+="${UFW_SSH_PORTS:+, }$p/tcp"; done
    echo "  SSH-порты в правилах: $UFW_SSH_PORTS"

    # IPV6=no означает, что ufw вообще не трогает ip6tables: политика остаётся
    # ACCEPT и все порты открыты миру по IPv6. Отключаем фильтрацию, только если
    # стека IPv6 уже нет в ядре — иначе пусть ufw его фильтрует.
    if [[ -d /proc/sys/net/ipv6 ]]; then
        sed -i 's/^IPV6=no/IPV6=yes/' /etc/default/ufw
        echo "  IPv6 ещё активен — фаервол будет фильтровать и его."
    else
        sed -i 's/^IPV6=yes/IPV6=no/' /etc/default/ufw
    fi
    sed -i 's|net/ipv4/icmp_echo_ignore_all=0|net/ipv4/icmp_echo_ignore_all=1|' /etc/ufw/sysctl.conf
    # Сброс ufw возвращает before.rules к заводскому — правила против торрентов
    # (и фильтра сетей, если она стоит) вписываем после сброса и до включения.
    UFW_FAILED=""
    if ! ufw_try --force reset || ! ufw_try default deny incoming || ! ufw_try default allow outgoing; then
        echo "  [СБОЙ] ufw не принял базовые настройки: $UFW_FAILED (см. $SETUP_LOG). Фаервол выключен."
        return 1
    fi
    # allow, а не limit: limit режет седьмое подключение за 30 секунд, и
    # агенты с частыми короткими сессиями упирались в него. Перебор паролей
    # всё равно невозможен (только ключи), а частых гостей банит fail2ban.
    for p in $ssh_ports; do ufw_try allow "$p/tcp" comment 'SSH' || true; done
    if [[ -n "$UFW_FAILED" ]]; then
        # Включить фаервол без порта SSH — потерять сервер
        echo "  [СБОЙ] порт SSH не открылся: $UFW_FAILED (см. $SETUP_LOG). Фаервол оставлен выключенным."
        return 1
    fi
    ufw_try allow 80/tcp comment 'HTTP' || true
    ufw_try allow 443/tcp comment 'HTTPS' || true
    ufw_try allow 443/udp comment 'QUIC / Hysteria2' || true
    ufw_try allow from "$PANEL_IP" to any port "$NODE_PORT" proto tcp comment 'API panel' || true
    ufw_try allow from "$mon" to any port 9100 proto tcp comment 'node_exporter' || true
    for p in ${UFW_EXTRA_PORTS:-}; do ufw_try allow "$p" comment 'extra' || true; done
    if ! torrent_rules_apply || ! rkn_rules_reapply; then
        echo "  Фаервол оставлен выключенным."
        return 1
    fi
    ufw --force enable >>"$SETUP_LOG" 2>&1 || true
    if ! ufw_active; then
        echo "  [СБОЙ] ufw не включился (см. $SETUP_LOG)"
        return 1
    fi
    echo "  Правил против торрентов: $(torrent_rules_count)"
    if [[ -n "$UFW_FAILED" ]]; then
        echo "  [СБОЙ] фаервол включён, но часть правил не принята: $UFW_FAILED"
        return 1
    fi
    return 0
}

# Блокировка торрентов: исходящие пакеты с сигнатурами BitTorrent/DHT в
# первых 300 байтах отбрасываются. В before.rules — до правила ESTABLISHED,
# иначе уже открытые соединения шли бы мимо.
TORRENT_MARK="# блокировка торрентов (remnawave-node-setup)"
torrent_rules_render() {
    local sig
    echo "$TORRENT_MARK"
    for sig in "BitTorrent protocol" "announce_peer" "get_peers" "find_node" "info_hash=" "peer_id="; do
        printf -- '-A ufw-before-output -m string --algo bm --from 0 --to 300 --string "%s" -j DROP\n' "$sig"
    done
    return 0
}

torrent_rules_apply() {
    [[ -f "$UFW_BEFORE" ]] || { echo "  [СБОЙ] нет $UFW_BEFORE"; return 1; }
    local tmp; tmp=$(mktemp)
    # Старые строки (свои и прежних ручных правок) убираем, потом вставляем
    # блок сразу после «# End required lines» — до ESTABLISHED
    grep -v -e '--algo bm --from 0 --to 300 --string' -e '^# блокировка торрентов' "$UFW_BEFORE" \
        | awk -v blk="$(torrent_rules_render)" '
            { print }
            /^# End required lines/ && !done { print blk; done=1 }
            END { if (!done) exit 3 }' > "$tmp" || {
        rm -f "$tmp"
        echo "  [СБОЙ] в $UFW_BEFORE нет строки «# End required lines» — правила не вставлены"
        return 1
    }
    cat "$tmp" > "$UFW_BEFORE"
    rm -f "$tmp"
    return 0
}

comp_fail2ban() {
    echo ">>> Настройка fail2ban..."
    # python3-systemd нужен для backend=systemd ниже; без него джейл sshd молча не стартует
    apt-get "${APT_WAIT[@]}" install -y fail2ban python3-systemd >>"$SETUP_LOG" 2>&1 || true
    cat <<EOF > "$FAIL2BAN_JAIL"
# Общий образец для нод (remnawave-node-setup). Баны через nftables (по умолчанию в Ubuntu)
[DEFAULT]
bantime  = 1h
findtime = 10m
maxretry = 5

[sshd]
enabled  = true
backend  = systemd
port     = $SSH_PORT
maxretry = 4
bantime  = 24h

[recidive]
enabled  = true
backend  = auto
logpath  = /var/log/fail2ban.log
bantime  = 1w
findtime = 1d
maxretry = 5
EOF
    systemctl enable fail2ban >/dev/null 2>&1 || true
    systemctl restart fail2ban >>"$SETUP_LOG" 2>&1
    # С backend=systemd fail2ban при старте вычитывает журнал за findtime/bantime,
    # на сервере с большим журналом это заметно дольше двух секунд.
    local i
    for i in $(seq 1 15); do
        ui_step_status "fail2ban: жду джейл sshd ($i/15)"
        if fail2ban-client status sshd >>"$SETUP_LOG" 2>&1; then
            return 0
        fi
        sleep 2
    done
    echo "  [СБОЙ] джейл sshd в fail2ban не поднялся за 30 сек (см. $SETUP_LOG)"
    return 1
}

# Добавляет в authorized_keys учётки ключи из многострочной переменной: по
# одному на строку, пустые и закомментированные строки пропускаются, кривые —
# с предупреждением. Возвращает 0, если в файле есть хотя бы один ключ.
add_keys_to_user() {
    local user="$1" keys="$2" H k
    H=$(getent passwd "$user" | cut -d: -f6)
    [[ -n "$H" ]] || return 1
    install -d -m 700 -o "$user" -g "$user" "$H/.ssh"
    touch "$H/.ssh/authorized_keys"
    while IFS= read -r k; do
        k=$(echo "$k" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
        [[ -z "$k" || "$k" == \#* ]] && continue
        if ssh_key_line_valid "$k"; then
            key_append "$H/.ssh/authorized_keys" "$k" || echo "  [!] Ключ не записался: ${k:0:40}..."
        else
            echo "  [!] Строка не похожа на SSH-ключ, пропущена: ${k:0:40}..."
        fi
    done <<< "$keys"
    chmod 600 "$H/.ssh/authorized_keys"
    chown -R "$user:$user" "$H/.ssh"
    [[ -s "$H/.ssh/authorized_keys" ]] && return 0
    return 1
}

# Учётка ИИ-агента. Без пароля (вход только по ключу), sudo без пароля — агент
# ставит и чинит то же, что и человек. Узнаётся по группе $AGENT_GROUP: по ней
# уведомление о входе пишет «ИИ-агент», а не обычный вход. Файл sudoers назван
# 91-agent-*, а не 90-*: по 90-* установщик находит админ-учётку человека.
comp_agent() {
    validate_agent_params
    if [[ -z "${AGENT_SSH_KEYS:-}" ]]; then
        echo "  Ключ агента не задан (AGENT_SSH_KEYS) — учётку не создаю."
        return 0
    fi
    echo ">>> Учётка ИИ-агента $AGENT_USER..."
    getent group "$AGENT_GROUP" >/dev/null 2>&1 || groupadd "$AGENT_GROUP"
    if ! id "$AGENT_USER" &>/dev/null; then
        adduser --disabled-password --gecos "AI agent (remnawave-node-setup)" "$AGENT_USER" >>"$SETUP_LOG" 2>&1
    fi
    usermod -aG "$AGENT_GROUP" "$AGENT_USER"
    getent group docker >/dev/null 2>&1 && usermod -aG docker "$AGENT_USER"

    local sf="/etc/sudoers.d/91-agent-$AGENT_USER"
    echo "$AGENT_USER ALL=(ALL) NOPASSWD:ALL" > "$sf"
    chmod 440 "$sf"
    if ! visudo -c >/dev/null 2>>"$SETUP_LOG"; then
        echo "  [СБОЙ] sudoers не проходит проверку — убираю файл агента"
        rm -f "$sf"
        return 1
    fi
    if ! add_keys_to_user "$AGENT_USER" "$AGENT_SSH_KEYS"; then
        echo "  [СБОЙ] у $AGENT_USER не оказалось ни одного рабочего ключа"
        return 1
    fi
    echo "  Готово: вход ssh -p $SSH_PORT $AGENT_USER@сервер, sudo без пароля."
    return 0
}

# Ключи сервера, доставшиеся от образа хостера.
#
# Ключи бывают подписаны именем машины, на которой собирали образ. Значит, у
# всех серверов из этого образа они одинаковые, и любой из них может выдать
# себя за ваш.
# Признак — имя хоста в подписи ключа не совпадает с именем этого сервера.
# Делается один раз за жизнь сервера (метка в /etc/remnawave-node-setup): иначе после
# смены hostname ключи перевыпускались бы при каждом запуске.
comp_hostkeys() {
    local marker="$HOSTKEYS_DONE" f c bad="" stamp hn
    if [[ -f "$marker" ]]; then
        echo "  Ключи сервера уже проверялись — не трогаю."
        return 0
    fi
    mkdir -p "$(dirname "$marker")"
    hn=$(hostname)
    for f in /etc/ssh/ssh_host_*_key.pub; do
        [[ -e "$f" ]] || continue
        c=$(awk '{print $3}' "$f"); c="${c#*@}"
        [[ -z "$c" || "$c" == "$hn" || "$c" == "${hn%%.*}" ]] && continue
        bad+=" $(basename "$f" .pub)(${c})"
    done
    # Образ без ED25519, зато с DSA и ключом SSHv1 (ssh_host_key) — так пришёл
    # сервер у одного из хостеров: подпись совпадала с именем, а набор устарел
    # и, скорее всего, тоже общий для всех серверов из образа
    [[ -s /etc/ssh/ssh_host_ed25519_key ]] || bad+=" ed25519(нет)"
    for f in /etc/ssh/ssh_host_dsa_key /etc/ssh/ssh_host_key; do
        [[ -e "$f" ]] && bad+=" $(basename "$f")(устаревший)"
    done
    if [[ -z "$bad" ]]; then
        echo "  Ключи сервера выпущены на этом сервере — менять не нужно."
        touch "$marker"
        return 0
    fi
    echo ">>> Ключи сервера достались от образа хостера:$bad"
    echo "    У всех серверов из этого образа они одинаковые — выпускаю свои."
    stamp=$(date +%Y%m%d%H%M%S)
    mkdir -p "$RH_BACKUP_DIR/ssh-hostkeys.$stamp"
    cp -a /etc/ssh/ssh_host_* "$RH_BACKUP_DIR/ssh-hostkeys.$stamp/"
    chmod 700 "$RH_BACKUP_DIR/ssh-hostkeys.$stamp"
    rm -f /etc/ssh/ssh_host_*
    ssh-keygen -A >>"$SETUP_LOG" 2>&1 || true
    if [[ ! -s /etc/ssh/ssh_host_ed25519_key ]]; then
        echo "  [СБОЙ] новые ключи не создались — возвращаю прежние"
        cp -a "$RH_BACKUP_DIR/ssh-hostkeys.$stamp/"ssh_host_* /etc/ssh/
        return 1
    fi
    touch "$marker"
    # Уже открытые сессии не рвутся; новые подключения видят новые ключи
    systemctl try-restart ssh >>"$SETUP_LOG" 2>&1 || true
    echo "  Готово, прежние ключи — в $RH_BACKUP_DIR/ssh-hostkeys.$stamp"
    echo "  Новые отпечатки (при первом входе ssh спросит подтверждение):"
    for f in /etc/ssh/ssh_host_*_key.pub; do
        ssh-keygen -lf "$f" 2>/dev/null | awk '{print "    " $2 "  " $NF}'
    done
    return 0
}

# Отпечаток ключа сервера ED25519 — тот, что ssh покажет при первом входе
hostkey_fingerprint() {
    ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub 2>/dev/null | awk '{print $2}'
    return 0
}

# Готовый профиль для ssh-mcp (config.toml) — входить агентом, а если учётки
# агента нет, то админ-учёткой. Хост — IP, а не домен: за оранжевым облаком
# Cloudflare домен ведёт на Cloudflare, и SSH по нему не пройдёт.
ssh_mcp_profile() {
    local user="$ADMIN_USER" fp name
    if [[ -n "${AGENT_USER:-}" ]] && id "$AGENT_USER" &>/dev/null \
       && id -nG "$AGENT_USER" 2>/dev/null | tr ' ' '\n' | grep -qx "$AGENT_GROUP"; then
        user="$AGENT_USER"
    fi
    fp=$(hostkey_fingerprint)
    name="node-$(printf '%s' "${SERVER_LABEL:-$(hostname -s)}" | tr 'A-Z ' 'a-z-' | tr -cd 'a-z0-9-')"
    cat <<EOF
[[profiles]]
name = "$name"
host = "${SERVER_IP:-IP_СЕРВЕРА}"
port = $SSH_PORT
user = "$user"
auth = "key"
keyRef = 'C:\Users\ВАШ_ПОЛЬЗОВАТЕЛЬ\.ssh\КЛЮЧ_АГЕНТА'
role = "admin"
approvalPolicy = "client-tool"
group = "sudo"
trustedHostKey = "${fp:-неизвестен}"
EOF
    return 0
}
