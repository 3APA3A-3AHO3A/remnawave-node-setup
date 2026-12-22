# ##########################################################################
#  ПОЛНАЯ УСТАНОВКА
#  Порядок шагов при установке с нуля
# ##########################################################################

# ##########################################################################
#  ПОЛНАЯ УСТАНОВКА
# ##########################################################################
full_install() {
    ui_title "Установка ноды Remnawave" "вопросы сейчас, потом работа без участия"
    # Проверки до вопросов: незачем тратить время человека, если сервер не готов
    if ! rh_preflight; then
        return 1
    fi
    RH_T0=$SECONDS
    if [[ -n "$STATE_LOADED" && -z "$NONINTERACTIVE" ]]; then
        ui_section "Найдены ответы прошлой установки"
        ui_kv "нода" "${SERVER_LABEL:-—}"
        ui_kv "панель" "${PANEL_IP:-—}"
        ui_kv "учётка и порт" "${ADMIN_USER}, ${SSH_PORT}"
        read -ep "Обновить с этими данными (без повторного ввода)? [Y/n]: " USE_SAVED || USE_SAVED=""
        if [[ "$USE_SAVED" =~ ^[Nn]$ ]]; then
            PANEL_IP=""; PANEL_HOSTKEY=""; REMNA_SECRET=""; SERVER_LABEL=""
            SSH_PUBLIC_KEY=""; SSH_EXTRA_KEYS=""; INSTALL_WARP=""; INSTALL_SPEEDTEST=""
            AGENT_SSH_KEYS=""; GEODATA=""; RKN_BLOCK=""; RKN_ALLOW=""; INSTALL_WARP_NATIVE=""; INSTALL_PSIPHON=""; PSIPHON_REGION=""
            INSTALL_XRAY_CLIENT=""; XRAY_SUB_URL=""; XRAY_SUB_UA=""; XRAY_SUB_BALANCER=""
            REMNANODE_VERSION=""
            CERT_MODE=""; STUB_NAMES=""; XRAY_FORK=""; MONITOR_IP=""; INSTALL_MONITOR=""
            SETUP_TG=""; TG_BOT_TOKEN=""; TG_CHAT_ID=""; TG_TOPIC_ID=""; TG_PROXY=""
            PANEL_SSH_PORT=""
        else
            USE_SAVED_YES=1
        fi
    fi
    # --- сбор всех ответов заранее ---
    ui_section "Шаг 1 из 5. Панель и нода"
    # Без || return 1 сбой ask_* потерялся бы: full_install вызывается из if,
    # а там set -e не действует.
    ask_panel_ip || return 1; ask_secret || return 1
    ask_node_label || return 1
    ask_node_version
    validate_mtu

    ui_section "Шаг 2 из 5. Сайт и сертификат"
    ask_site || return 1
    [[ -n "${USE_SAVED_YES:-}" && -n "${CERT_MODE:-}" ]] || ask_cert_mode

    ui_section "Шаг 3 из 5. Доступ по SSH"
    # Чистый сервер со стандартным портом: предлагаем случайный, а не 22
    if [[ -z "$NONINTERACTIVE" && "$SSH_PORT" == 22 && ! -f "$SSH_HARDEN_FILE" ]]; then
        SSH_PORT=$(random_ssh_port); SSH_PORT_RANDOM="$SSH_PORT"
        ui_info "порт SSH лучше сменить: предложен случайный; откройте его и в сетевом экране хостера, если он есть"
    fi
    ask_ssh_params
    ui_info "учётка «$ADMIN_USER», порт $SSH_PORT; вход под root и по паролю будут закрыты"
    # И с файлом ответов: с кривым ключом установка закрыла бы вход на сервер
    ask_ssh_key || return 1
    if [[ -z "$NONINTERACTIVE" ]]; then
        ask_extra_keys
        ask_agent_key
    fi

    ui_section "Шаг 4 из 5. Что поставить"
    if [[ -z "$NONINTERACTIVE" ]]; then
        # Повторная установка с сохранёнными ответами: набор уже выбран
        if [[ -n "${USE_SAVED_YES:-}" && -n "${INSTALL_WARP:-}" && -n "${INSTALL_PSIPHON:-}" ]]; then
            kit_apply base
            ui_info "набор — как в прошлый раз"
        else
            ask_kit
        fi
        if xrayc_wanted; then
            ask_xray_sub || return 1
            [[ -z "${TG_PROXY:-}" ]] && TG_PROXY="$XRAYC_PROXY"
        fi
    fi
    if [[ -z "$NONINTERACTIVE" ]]; then
        ui_info "метрики читает remnawave-monitoring; нет такого сервера — просто Enter"
        ask_yn INSTALL_MONITOR n "Подключить ноду к мониторингу?"
        [[ "$INSTALL_MONITOR" == y ]] || MONITOR_IP="${MONITOR_IP:-$PANEL_IP}"
    fi
    ask_monitor_ip || return 1

    ui_section "Шаг 5 из 5. Уведомления в Telegram"
    if [[ -z "$NONINTERACTIVE" ]]; then
        ui_info "сообщают о падении и подъёме ноды, перезагрузке и входах по SSH"
        [[ -n "${TG_BOT_TOKEN:-}" ]] && SETUP_TG="y"
        ask_yn SETUP_TG y "Включить уведомления?"
        if [[ "$SETUP_TG" == y ]]; then ask_telegram; else ui_warn "о падении ноды никто не сообщит; включить позже — меню, 2 -> 11"; fi
    fi
    # Без файла ответов ask_* выше уже спросили; с ним — те же значения по умолчанию
    if [[ -n "$NONINTERACTIVE" ]]; then
        # Файл ответов без Telegram: при терминале спросить, а не ставить без уведомлений
        if [[ ! "${SETUP_TG:-y}" =~ ^[Nn]$ ]] && can_ask && [[ -z "${TG_BOT_TOKEN:-}" || -z "${TG_CHAT_ID:-}" ]]; then
            ui_info "в файле ответов их нет; отключить совсем — SETUP_TG=\"n\""
            local _ni="$NONINTERACTIVE"; NONINTERACTIVE=""
            ask_telegram
            NONINTERACTIVE="$_ni"
        fi
    fi
    # С xray-клиентом Telegram по умолчанию идёт через него, а geo-базы нужны
    # его конфигу (он берёт базы ноды)
    if xrayc_wanted; then
        [[ -z "${TG_PROXY:-}" ]] && TG_PROXY="$XRAYC_PROXY"
        GEODATA="y"
    fi
    # Уведомления пропускаются только явным «n». Во всех прочих случаях шаг в
    # списке, и без токена он честно падает в сводке, а не значится «пропущен»
    [[ "${SETUP_TG:-}" =~ ^[Nn]$ ]] && SETUP_TG="n" || SETUP_TG="y"

    ask_plan || return 1

    save_state   # запомнить ответы для будущих обновлений
    get_server_ip || true
    ui_title "Ставлю ноду $SERVER_LABEL" "вопросов больше не будет · подробный лог: $SETUP_LOG"
    sleep 1

    # --- выполнение (каждый шаг пишет результат в сводку) ---
    RH_FULL_INSTALL=1
    do_step "Swap" comp_swap
    # Пакеты — фундамент. Без них не встанут ни нода, ни сертификат, ни fail2ban,
    # ни docker, и человек получает шесть сбоев по одной причине плюс отчёт,
    # в котором половина строк врёт. Останавливаемся здесь: SSH ещё не тронут,
    # сервер в том же состоянии, что и до запуска.
    if ! do_step_required "Пакеты и обновление системы" comp_packages; then
        # Скрипт сам смотрит, в apt ли дело, а не отправляет человека набирать
        # команды. Прежняя подсказка «pgrep -a '...'» к тому же искала apt по
        # имени процесса и показывала бы постоянный демон ожидания выключения
        # как держателя блокировки — ждать пришлось бы вечно.
        local who; who=$(apt_busy_who)
        ui_title "Установка остановлена" "пакеты не установились — без них не будет ни ноды, ни сертификата"
        if [[ -n "$who" ]]; then
            ui_warn "apt до сих пор занят другим процессом:"
            printf '%s\n' "$who" | sed 's/^/        /'
            ui_info "обычно это автообновление после первой загрузки; дождитесь его"
            ui_info "или притормозите на время установки:"
            ui_info "  systemctl stop unattended-upgrades apt-daily.timer apt-daily-upgrade.timer"
        else
            ui_ok "apt сейчас свободен — значит, дело не в блокировке"
            ui_info "причина — в строках под упавшим шагом выше; целиком в логе:"
            ui_info "  grep -A40 '=== ШАГ: Пакеты' $SETUP_LOG | tail -41"
        fi
        echo
        ui_info "ничего не сломано: SSH не менялся, сервер в том же состоянии,"
        ui_info "что и до запуска. Разберитесь с причиной и запустите установку заново."
        ui_rule
        return 1
    fi
    do_step "Время UTC + синхронизация" comp_time
    do_step "Пользователь $ADMIN_USER" comp_user
    [[ -n "${AGENT_SSH_KEYS:-}" ]] && do_step "Учётка ИИ-агента" comp_agent || skip_step "Учётка ИИ-агента (ключ не задан)"
    do_step "Ключи сервера" comp_hostkeys
    sshd_rundir
    local ssh_was; ssh_was=$(sshd -T 2>/dev/null | awk '/^port /{print $2; exit}' || true)
    do_step "Харденинг SSH" comp_ssh
    # Порт не сменился — дальше (fail2ban, отчёт) в ходу прежний
    if [[ -z "$SSH_HARDENED" && -n "$ssh_was" ]]; then SSH_PORT="$ssh_was"; save_state; fi
    do_step "fail2ban" comp_fail2ban
    do_step "Автообновления безопасности" comp_autoupdates
    do_step "UFW-фаервол + блокировка торрентов" comp_ufw
    rkn_block_enabled && do_step "Фильтр сетей сканеров" comp_rkn_block || skip_step "Фильтр сетей сканеров"
    do_step "Sysctl-тюнинг" comp_sysctl
    do_step "MTU" comp_mtu
    do_step "Ожидание сети при загрузке" comp_boot_wait
    do_step "Docker" comp_docker
    do_step "Защита диска (лог-ротация)" comp_disk
    [[ "$INSTALL_SPEEDTEST" =~ ^[Yy]$ ]] && do_step "Speedtest CLI" comp_speedtest || skip_step "Speedtest CLI"
    [[ "$INSTALL_WARP" =~ ^[Yy]$ ]] && do_step "Cloudflare WARP" comp_warp || skip_step "Cloudflare WARP"
    [[ "${INSTALL_WARP_NATIVE:-n}" =~ ^[Yy]$ ]] && do_step "warp-native" comp_warp_native || skip_step "warp-native"
    [[ "${INSTALL_PSIPHON:-n}" =~ ^[Yy]$ ]] && do_step "Psiphon" comp_psiphon || skip_step "Psiphon"
    # Базы — до ноды: тогда compose сразу пишется с томами. И до xray-клиента:
    # его конфиг ссылается на те же geo-базы
    [[ "${GEODATA:-y}" =~ ^[Yy]$ ]] && do_step "Geo-базы (Loyalsoldier)" comp_geodata || skip_step "Geo-базы (Loyalsoldier)"
    # xray-клиент — до Telegram: если он нужен, уведомления идут только через него
    xrayc_wanted && do_step "Прокси-клиент для уведомлений" comp_xray_client || skip_step "Прокси-клиент для уведомлений"
    # Telegram — до ноды: тогда сторож и плановые перезапуски работают с самого начала
    [[ "$SETUP_TG" == y ]] && do_step "Telegram-уведомления" comp_telegram || skip_step "Telegram-уведомления"
    xray_fork_wanted && do_step "Ядро Xray (форк)" comp_xray_fork || skip_step "Ядро Xray (форк)"
    do_step "Нода Remnanode" comp_node
    do_step "Сайт ноды в nginx" comp_web_site
    case "$(cert_mode)" in
        letsencrypt) do_step "Сертификат Let's Encrypt" comp_cert ;;
        manual)      comp_cert >>"$SETUP_LOG" 2>&1 || true
                     skip_step "Сертификат (положите свой в $NGINX_SSL)" ;;
        *)           do_step "node-pull (сертификат и сайт с панели)" comp_cert ;;
    esac
    # После WARP и Psiphon: проверяет выходы, которые реально поставились
    egressmon_wanted && do_step "Метрики для мониторинга" comp_egressmon || skip_step "Метрики для мониторинга"
    [[ "$INSTALL_WARP" =~ ^[Yy]$ ]] && do_step "Сторож WARP" comp_warpwatch || skip_step "Сторож WARP"
    do_step "Чистка зависших соединений" comp_finwait

    local fails; fails=$(ui_fail_count "${SUMMARY[@]}")
    if [[ "$fails" -eq 0 ]]; then
        notify_telegram "🚀 Нода установлена ($(date '+%H:%M:%S %Z'))"
    else
        notify_telegram "⚠️ Нода установлена с ошибками: $fails ($(date '+%H:%M:%S %Z')). Отчёт: $REPORT_FILE"
    fi

    print_summary

    if [[ -z "$NONINTERACTIVE" ]]; then
        echo
        ui_info "отчёт сохранён в $REPORT_FILE"
        [[ "$ADMIN_PASS_SOURCE" == "generated" ]] && \
            ui_warn "пароль учётки показан выше один раз: ни в отчёт, ни в журнал он не записан"
        if [[ -n "${NODE_PULL_PENDING:-}" ]]; then
            ui_warn "не забудьте добавить строку node-pull на панели (она выше, в отчёте)"
        fi
        read -ep "Доустановить/переустановить что-то в меню перед ребутом? [y/N]: " ADDC || ADDC=""
        [[ "$ADDC" =~ ^[Yy]$ ]] && components_menu
        read -ep "Перезагрузить сервер сейчас? [Y/n]: " RB || RB=""
        if [[ "$RB" =~ ^[Nn]$ ]]; then
            echo "Ок. Позже перезагрузи вручную (новое ядро и порт SSH): reboot"
            return
        fi
    elif [[ "${AUTO_REBOOT:-y}" =~ ^[Nn]$ ]]; then
        # Файл ответов с AUTO_REBOOT="n": перезагрузку делает человек сам
        # (установку мог запустить агент, которому перезагружать нельзя)
        ui_warn "перезагрузка отключена (AUTO_REBOOT=n): новое ядро и порт SSH заработают после reboot"
        return
    fi
    # Пароль показан один раз, а после перезагрузки экрана уже нет
    if [[ -n "$NONINTERACTIVE" && -t 0 && -t 1 && "$ADMIN_PASS_SOURCE" == "generated" && -n "$ADMIN_PASS" ]]; then
        ui_warn "сохраните пароль учётки — он выше и больше нигде не записан"
        read -rp "Перезагрузка через 2 минуты. Enter — сразу, Ctrl+C — отменить: " -t 120 _ || true
        echo
    else
        echo "Перезагрузка через 10 секунд (Ctrl+C — отменить)..."
        sleep 10
    fi
    reboot
}
