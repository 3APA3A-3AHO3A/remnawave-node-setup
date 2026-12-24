# ##########################################################################
#  ПРОВЕРКИ ПЕРЕД СТАРТОМ И УСТОЙЧИВОСТЬ К ОБРЫВУ СВЯЗИ
#
#  Два разных урока, оба с живых нод.
#
#  Первый: на только что созданном сервере cloud-init ещё дорабатывает и держит
#  apt первым автообновлением. Установщик падал на первой же команде, а за ним
#  сыпалось всё, что зависит от пакетов. Лечится ожиданием, а не спешкой.
#
#  Второй: установка идёт минуты, а ssh рвётся. Если процесс висит на терминале,
#  обрыв уносит установку на середине — пакеты доставлены, нода нет, sshd уже
#  перезапущен на новом порту. Поэтому работаем внутри tmux: сессия переживает
#  обрыв, и к ней можно вернуться.
# ##########################################################################

RH_SESSION="node-setup"
RH_LOCK="/run/remnawave-node-setup.lock"
RH_RUN_ROOT="/run"      # здесь временная папка запуска без терминала


# Ждём чужой apt. Молча ждать нельзя: человек должен понимать, почему пауза.
rh_wait_apt() {
    local max="${1:-600}" waited=0
    rh_apt_busy || return 0
    ui_spin_start "Ждём чужой apt (автообновление сервера)"
    while rh_apt_busy && [[ "$waited" -lt "$max" ]]; do
        ui_step_status "Ждём чужой apt — $(apt_busy_who | head -1 | cut -c1-40)"
        sleep 3
        waited=$(( waited + 3 ))
    done
    if rh_apt_busy; then
        ui_spin_stop 1
        ui_info "apt занят уже $(ui_mmss "$waited") — дальше пойдём с ожиданием блокировки"
        return 1
    fi
    ui_spin_stop 0
    return 0
}

# cloud-init на облачных образах сам ставит обновления при первой загрузке.
# Дождаться его — самый честный способ не драться с ним за dpkg.
rh_wait_cloud_init() {
    command -v cloud-init >/dev/null 2>&1 || return 0
    cloud-init status 2>/dev/null | grep -q 'status: done' && return 0
    ui_spin_start "Ждём cloud-init (первичная настройка сервера)"
    timeout 420 cloud-init status --wait >/dev/null 2>&1 || true
    ui_spin_stop 0
    return 0
}

# Проверки, после которых понятно, можно ли вообще начинать.
# Только читает: ничего не ставит и не правит.
rh_preflight() {
    local rc=0 v
    ui_section "Проверка сервера"

    if ! command -v apt-get >/dev/null 2>&1; then
        ui_err "нет apt-get — скрипт рассчитан на Debian/Ubuntu"
        return 1
    fi
    ui_ok "система: $(. /etc/os-release 2>/dev/null && echo "$PRETTY_NAME") | ядро $(uname -r)"

    # Диск. Docker с образом ноды и пакеты — это единицы гигабайт.
    v=$(df -BM --output=avail / 2>/dev/null | tail -1 | tr -cd '0-9')
    v="${v:-0}"
    if [[ "$v" -lt 2048 ]]; then
        ui_err "на / свободно ${v} МБ — этого не хватит даже на пакеты"
        rc=1
    elif [[ "$v" -lt 5120 ]]; then
        ui_warn "на / свободно ${v} МБ — впритык, образ ноды и логи могут упереться"
    else
        ui_ok "на / свободно ${v} МБ"
    fi

    v=$(free -m 2>/dev/null | awk '/^Mem:/{print $2}')
    v="${v:-0}"
    if [[ "$v" -lt 700 ]]; then
        ui_warn "памяти ${v} МБ — мало, но swap 2 ГБ скрипт создаст сам"
    else
        ui_ok "памяти ${v} МБ"
    fi

    if getent hosts archive.ubuntu.com >/dev/null 2>&1 \
       || getent hosts deb.debian.org >/dev/null 2>&1; then
        ui_ok "DNS и сеть отвечают"
    else
        ui_err "не резолвятся репозитории — без сети ставить нечего"
        rc=1
    fi

    if command -v sshd >/dev/null 2>&1; then
        ui_ok "sshd на месте"
    else
        ui_warn "sshd не найден — харденинг SSH будет нечего настраивать"
    fi

    # Съехавшие часы — это сертификат «ещё не действует» и отказ TLS у клиентов
    v=$(date +%Y)
    if [[ "$v" -lt 2024 ]]; then
        ui_warn "часы показывают $v год — TLS и сертификат не заработают, поправьте время"
    fi

    rh_wait_cloud_init
    rh_wait_apt 600 || true

    if [[ "$rc" -ne 0 ]]; then
        ui_note ""
        ui_err "Сервер к установке не готов — смотрите строки выше."
        return 1
    fi
    return 0
}

# ##########################################################################
#  Один запуск на сервер и жизнь после обрыва ssh
# ##########################################################################

# Второй установщик на том же сервере — это два apt, два перезапуска sshd и
# гонка за одни и те же файлы. Пускаем ровно один.
rh_take_lock() {
    command -v flock >/dev/null 2>&1 || return 0
    # Фигурные скобки обязательны. «exec 9>файл 2>/dev/null» без них значит не
    # «открой файл, скрыв ошибку», а «отправь stderr всего скрипта в никуда
    # навсегда» — и пропадают все приглашения read (bash пишет их в stderr) и
    # аварийные сообщения. Так и было, проверено.
    { exec 9>"$RH_LOCK"; } 2>/dev/null || return 0
    if ! flock -n 9; then
        echo
        echo "  На этом сервере уже работает другой запуск установщика."
        echo "  Если он идёт в отключённой сессии — подключитесь к ней:"
        echo "      sudo tmux attach -t $RH_SESSION"
        echo "  Если это остаток от оборвавшегося запуска — проверьте: pgrep -a setup.sh"
        echo
        exit 1
    fi
    return 0
}

rh_in_multiplexer() {
    [[ -n "${TMUX:-}" || -n "${STY:-}" ]] && return 0
    return 1
}

# Перезапуск себя внутри tmux. Вопросы при этом работают как обычно — это
# тот же терминал, просто пережимающий обрыв связи.
rh_session_guard() {
    [[ -n "${RH_LIB_ONLY:-}" || -n "${RH_NO_TMUX:-}" ]] && return 0
    rh_in_multiplexer && return 0
    unset TMUX_PANE     # без TMUX это остаток чужого окна, tmux открыл бы своё там
    # Спросить некого. Если вопросов и не будет, сессию открываем
    # отсоединённую, а сами ждём её конца.
    if [[ ! -t 0 ]]; then
        rh_unattended "$@" || return 0
        rh_session_detached "$@"
        return 0
    fi
    # Ввод есть, а показать tmux негде: вывод идёт в файл или терминал «тупой».
    # Вопросы ещё возможны, поэтому остаёмся здесь.
    if [[ ! -t 1 || -z "${TERM:-}" || "${TERM:-}" == "dumb" ]]; then
        rh_unattended "$@" && ui_info "терминал не подходит для tmux; чтобы установка пережила обрыв связи, добавьте к команде </dev/null" >&2
        return 0
    fi

    rh_need_tmux || return 0
    rh_self_file || return 0

    local cmd d
    cmd=$(rh_self_cmd "$@")
    if d=$(mktemp -d "$RH_RUN_ROOT/node-setup.XXXXXX" 2>/dev/null); then
        echo $$ > "$d/pid"
        rh_env_launcher "$d" "rm -rf $d" "$@"
        cmd="bash $d/start"
    fi
    # После выхода скрипта окно не закрываем: иначе итоговый отчёт с паролем
    # учётки мелькнёт и исчезнет вместе с сессией.
    cmd+='; printf "\n  Готово. Enter — закрыть окно. "; read -r _'

    ui_title "Работаю внутри tmux" "если ssh оборвётся: sudo tmux attach -t $RH_SESSION"
    rh_tmux_hint
    printf '\n  %sEnter — начать.%s ' "$C_B" "$C_R"
    read -r _ || true

    # Сессия уже идёт (второй запуск или возврат после обрыва) — подключаемся.
    if tmux has-session -t "=$RH_SESSION" 2>/dev/null; then
        [[ -z "$d" ]] || rm -rf "$d"
        rh_tmux_session_opts
        exec tmux -u attach-session -t "=$RH_SESSION:"
    fi
    if ! rh_tmux_open "$RH_SESSION" "$cmd"; then
        [[ -z "$d" ]] || rm -rf "$d"
        ui_warn "не смог открыть сессию tmux — работаю без неё"
        ui_info "не закрывайте окно до конца установки"
        return 0
    fi
    rh_tmux_session_opts
    exec tmux -u attach-session -t "=$RH_SESSION:"
}

# Открыть сессию $1 с командой $2, не подключаясь к ней.
# Длину истории tmux берёт при создании окна, а не потом. Поэтому сессия
# создаётся с окном-заглушкой, настраивается, и только затем открывается
# окно с установщиком, а заглушка закрывается. Всё одной командой tmux.
# Глобальные настройки (/etc/tmux.conf, -g) не трогаем — только эту сессию.
# Внутри цепочки цель не указываем: текущая сессия — только что созданная.
# Сервер tmux хранит окружение, с которым запущен, и отдаёт его следующим
# сессиям. Поэтому даём ему только необходимое, без ответов и секретов.
rh_tmux_open() {
    env -i PATH="$PATH" HOME="${HOME:-/root}" SHELL=/bin/bash TERM="${TERM:-dumb}" LANG="${LANG:-C.UTF-8}" \
        ${LC_ALL:+LC_ALL="$LC_ALL"} ${TMUX_TMPDIR:+TMUX_TMPDIR="$TMUX_TMPDIR"} \
        tmux -u new-session -d -s "$1" -n wait 'sleep 60' \; \
        set-option history-limit 50000 \; \
        new-window -n setup "$2" \; \
        kill-window -t wait 2>/dev/null
}

# Запуск без вопросов: файл ответов, починка или NONINTERACTIVE из окружения.
# Меню без терминала в tmux не уводим: его ответы идут через stdin.
rh_unattended() {
    [[ "${1:-}" == "--repair" || -n "${NONINTERACTIVE:-}" ]] && return 0
    # /dev/stdin и <(...) другому процессу не передать
    [[ -f "${1:-}" && ! "$1" =~ ^/(dev|proc)/ ]] && return 0
    return 1
}

rh_need_tmux() {
    if ! command -v tmux >/dev/null 2>&1; then
        # Короткий таймаут: ждать десять минут ради tmux бессмысленно,
        # без него установка тоже пройдёт — просто менее живучей.
        ui_info "ставлю tmux, чтобы установка пережила обрыв ssh (до минуты)..."
        apt-get -o DPkg::Lock::Timeout=30 install -y tmux >/dev/null 2>&1 \
            || { apt-get -o DPkg::Lock::Timeout=30 update -qq >/dev/null 2>&1 \
                 && apt-get -o DPkg::Lock::Timeout=30 install -y tmux >/dev/null 2>&1; } \
            || true
    fi
    if ! command -v tmux >/dev/null 2>&1; then
        ui_warn "tmux поставить не удалось — установка не переживёт обрыв ssh"
        ui_info "не закрывайте окно до конца установки"
        return 1
    fi
    return 0
}

# Путь к установщику — в RH_SELF
rh_self_file() {
    # bash <(curl ...) — «файл» здесь временный канал /dev/fd/NN. Сервер tmux
    # его не унаследует, и установка внутри tmux не стартовала вовсе (проверено
    # на сервере). Поэтому в таком случае сохраняем установщик в файл.
    local self="$0"
    if [[ ! -f "$self" ]]; then
        self="/root/remnawave-node-setup.sh"
        if ! curl -fsSL --max-time 60 "$SETUP_URL" -o "$self" 2>/dev/null || ! bash -n "$self" 2>/dev/null; then
            rm -f "$self"
            ui_warn "не смог сохранить установщик в файл — работаю без tmux"
            ui_info "не закрывайте окно до конца установки"
            return 1
        fi
        chmod 700 "$self"
    fi
    RH_SELF="$self"
    return 0
}

rh_self_cmd() {
    printf 'bash %q' "$RH_SELF"
    [[ $# -eq 0 ]] || printf ' %q' "$@"
}

# $1/start — запуск установщика с нашим окружением: сервер tmux живёт со своим,
# в нём может не быть наших переменных и могут быть чужие. $2 — чем убрать за
# собой файл окружения, дальше параметры установщика. Имена переменных в файле
# любые, поэтому свои — с приставкой, а пути вписаны прямо в текст.
rh_env_launcher() {
    local d="$1" clean="$2"; shift 2
    ( umask 077; export -p > "$d/env" )
    {
        printf 'start() {\n'
        printf '    local __rh_v; for __rh_v in $(compgen -e); do unset "$__rh_v"; done 2>/dev/null\n'
        printf '    source %q 2>/dev/null; %s\n' "$d/env" "$clean"
        printf '    export TERM="$__rh_term" TMUX="$__rh_tmux" TMUX_PANE="$__rh_pane"\n'
        printf '    exec %s\n}\n' "$(rh_self_cmd "$@")"
        printf '__rh_term="$TERM" __rh_tmux="$TMUX" __rh_pane="$TMUX_PANE"\nstart\n'
    } > "$d/start"
}

# Установка без терминала (cron, ssh без -t, агент, nohup). Идёт в
# отсоединённой сессии, а этот процесс повторяет её вывод и возвращает её код.
# Вызвавшему всё видно как раньше, но обрыв связи установку не прерывает.
# Возврат 0 — сессии нет, работаем дальше здесь; иначе функция не вернётся.
rh_session_detached() {
    [[ -w "$RH_RUN_ROOT" ]] || return 0     # не root: дальше скрипт сам это скажет
    rh_need_tmux || return 0
    rh_self_file || return 0
    local d name="$RH_SESSION" last="" pid code keep=1
    # Остатки запусков, которые закрыли посреди работы: в выводе бывает пароль
    for d in "$RH_RUN_ROOT"/node-setup.*/; do
        pid=$(cat "$d/pid" 2>/dev/null || true)
        [[ -n "$pid" ]] && ! kill -0 "$pid" 2>/dev/null && rm -rf "$d"
    done
    d=$(mktemp -d "$RH_RUN_ROOT/node-setup.XXXXXX") || return 0
    echo $$ > "$d/pid"
    [[ "${1:-}" == "--repair" ]] && keep=""     # у починки отчёта с паролем нет

    # stdin пустой: спрашивать некого, вопрос повесил бы установку навсегда.
    # Вывод сразу в файл, а не через канал: иначе конца ждали бы и служб,
    # которые чужой установщик оставил в фоне.
    rh_env_launcher "$d" "rm -f $d/env" "$@"
    : > "$d/out"
    {
        printf 'D=%q; CALLER=%q; KEEP=%q\n' "$d" "$$" "$keep"
        cat <<'RUN'
main() {
    echo $$ > "$D/pid.new"; mv "$D/pid.new" "$D/pid"
    tail -n +1 -s 0.3 -f "$D/out" &
    bash "$D/start" >> "$D/out" 2>&1 </dev/null
    echo $? > "$D/code.new"; mv "$D/code.new" "$D/code"
    sleep 1; kill %1
    # Ждём, пока вызвавший дочитает вывод; если его уже нет — не ждём
    while [[ ! -e "$D/seen" ]] && kill -0 "$CALLER"; do sleep 0.3; done
    local seen=""; [[ -e "$D/seen" ]] && seen=1
    rm -rf "$D"
    [[ -n "$seen" && -z "$KEEP" ]] && exit 0
    # Окно с отчётом держим сутки: пароля учётки больше нигде нет, а «вывод
    # отправлен» ещё не значит «дошёл». Имя освобождаем для новых запусков.
    [[ -n "$seen" ]] && tmux rename-session "node-setup-done-$$"
    printf '\n  Готово. Enter — закрыть окно. '; read -r -t 86400 _
    exit 0
} 2>/dev/null
trap : INT      # Ctrl+C останавливает установщик, а не это окно
main
RUN
    } > "$d/run"
    # Имя занято: идёт другая установка (тогда остановит замок) или осталось
    # окно с отчётом прошлой. Чужую сессию не трогаем.
    if ! rh_tmux_open "$name" "bash $d/run"; then
        name="$RH_SESSION-$$"
        if ! rh_tmux_open "$name" "bash $d/run"; then
            rm -rf "$d"
            ui_warn "не смог открыть сессию tmux — работаю без неё"
            return 0
        fi
    fi
    RH_SESSION="$name" rh_tmux_session_opts
    ui_info "установка идёт в tmux и переживёт обрыв связи; смотреть: sudo tmux attach -t $name"

    # Место в файле помнит дескриптор, каждый cat продолжает с него. Последний —
    # уже после конца установки, поэтому хвост не теряется и у медленного
    # читателя (tail -f --pid его терял).
    exec 8<"$d/out"
    while [[ -z "$last" ]]; do
        if [[ -e "$d/code" ]] || ! tmux has-session -t "=$name" 2>/dev/null; then last=1; fi
        # Читать вывод больше некому (связь оборвалась) — выходим, установка идёт
        cat <&8 || exit 1
        [[ -n "$last" ]] || sleep 0.3
    done
    exec 8<&-
    if [[ ! -e "$d/code" ]]; then
        rm -rf "$d"
        ui_err "сессия tmux закрылась до конца установки"
        exit 1
    fi
    code=$(cat "$d/code")
    : > "$d/seen"
    exit "$code"
}

# Мышь и подсказка внизу экрана — только для нашей сессии.
rh_tmux_session_opts() {
    # «=имя:» — точное имя сессии; без двоеточия set-option его не находит.
    local t="=$RH_SESSION:"
    # Окно одно, список окон не нужен — так подсказка влезает в 80 колонок.
    tmux set-option -t "$t" mouse on \; \
         set-option -t "$t" status-left '' \; \
         set-option -t "$t" status-right-length 80 \; \
         set-option -w -t "$t" window-status-format '' \; \
         set-option -w -t "$t" window-status-current-format '' \; \
         set-option -t "$t" status-right \
         ' колесо: листать | q: к вводу | Shift+мышь: выделить | Ctrl+B D: свернуть ' \
         >/dev/null 2>&1 || true
    return 0
}

# Что нажимать внутри tmux. Показываем до входа — экран меню потом очищается,
# а короткая версия всё время висит в строке внизу.
rh_tmux_hint() {
    ui_note ""
    ui_note "${C_B}Внутри tmux:${C_R}"
    ui_note "  • колесо мыши — листать вывод вверх и вниз;"
    ui_note "  • пока листаете, ввод не идёт в установщик: q (или долистать вниз) — вернуться;"
    ui_note "  • выделить и скопировать текст — мышью с зажатым Shift;"
    ui_note "  • свернуть, не прерывая установку: Ctrl+B, затем D;"
    ui_note "    вернуться: sudo tmux attach -t $RH_SESSION"
    ui_note "  • в конце установщик сам попросит Enter — и окно закроется."
    return 0
}
