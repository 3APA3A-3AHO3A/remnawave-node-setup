# ##########################################################################
#  ЗОНДЫ
#  Проверки состояния сервера, которые ТОЛЬКО ЧИТАЮТ. Общие для установщика и
#  диагностики: check.sh собирается и из этого модуля, и тест следит, чтобы
#  сюда не просочилось ничего пишущего.
# ##########################################################################

# IPv6 выключен: стека нет в ядре или его выключает наш sysctl-шаблон.
ipv6_off_or_pending() {
    [[ ! -d "$RH_IPV6_PROC" ]] && return 0
    grep -qE '^[[:space:]]*net\.ipv6\.conf\.all\.disable_ipv6[[:space:]]*=[[:space:]]*1' "$SYSCTL_FILE" 2>/dev/null && return 0
    return 1
}

# Включённые сайты nginx, которые слушают [::]. Без IPv6 такой сайт может не
# подняться — стоковый default установщик поэтому удаляет.
nginx_ipv6_listeners() {
    local f
    for f in "$NGINX_ENABLED"/*; do
        [[ -e "$f" ]] || continue
        grep -qE '^[[:space:]]*listen[[:space:]]+\[::\]' "$f" 2>/dev/null && basename "$f"
    done
    return 0
}

# Основной интерфейс — тот, через который идёт маршрут по умолчанию
default_iface() {
    ip -4 route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}'
    return 0
}

# Сколько сетей в наборе ipset защиты от сканеров (0 — набора нет)
rkn_set_count() {
    local n
    n=$(ipset list -t "$1" 2>/dev/null | awk -F': *' '/^Number of entries/{print $2}')
    echo "${n:-0}"
    return 0
}

# Включён ли ufw. Ровно «Status: active»: поиск подстроки «active» находит и
# «Status: inactive». LC_ALL=C — вывод ufw переводится на язык системы.
ufw_active() {
    local s
    s=$(LC_ALL=C ufw status 2>/dev/null || true)
    grep -q '^Status: active' <<< "$s" && return 0
    return 1
}

# Порты, на которых SSH слушает прямо сейчас. Порт systemd засчитываем, только
# если он из ssh.socket: systemd держит сокеты и других служб (cockpit, rpcbind).
# С «public» — без адресов 127.* и ::1 (проброс X11 и тому подобное).
sshd_ports() {
    local sock
    sock=$(systemctl show ssh.socket -p Listen 2>/dev/null | grep -oE '[0-9]+ \(Stream\)' | awk '{print $1}' | tr '\n' ' ' || true)
    ss -H -ltnp 2>/dev/null | awk -v sock=" $sock" -v pub="${1:-}" '
        { p = $4; sub(/.*:/, "", p); a = substr($4, 1, length($4) - length(p) - 1) }
        pub == "public" && a ~ /^(127\.|\[::1\]|\[::ffff:127\.)/ { next }
        /"sshd"/ || (/"systemd"/ && index(sock, " " p " ")) { print p }' | sort -un || true
    return 0
}

# Умеет ли nginx обрывать TLS для чужих имён (ssl_reject_handshake — с 1.19.4;
# в Ubuntu 22.04 — 1.18). Версию не узнать — считаем, что умеет.
nginx_can_reject_handshake() {
    local v
    v=$(nginx -v 2>&1 | grep -oE 'nginx/[0-9]+(\.[0-9]+)+' | head -1 | cut -d/ -f2 || true)
    [[ -n "$v" ]] || return 0
    [[ "$(printf '%s\n' 1.19.4 "$v" | sort -V | head -1)" == 1.19.4 ]] && return 0
    return 1
}

# Строки правил против торрентов в before.rules ufw (сколько их там)
torrent_rules_count() {
    local n
    n=$(grep -c -- '--algo bm --from 0 --to 300 --string' "$UFW_BEFORE" 2>/dev/null)
    echo "${n:-0}"
    return 0
}
