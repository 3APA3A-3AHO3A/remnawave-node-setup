# ##########################################################################
#  МЕНЮ
#  Главное меню и меню компонентов
# ##########################################################################

# ##########################################################################
#  МЕНЮ
# ##########################################################################
# Запуск компонента из меню.
# Обязательно через "if", а не напрямую: ERR-трап срабатывает даже при set +e,
# и любая ненулевая команда внутри comp_* убивала бы весь установщик.
# Внутри условия и set -e, и ERR-трап подавлены для всего поддерева вызова.
menu_step() {
    local label="$1"; shift
    if "$@"; then
        echo; ui_ok "$label"
    else
        echo; ui_err "$label — подробности в $SETUP_LOG"
    fi
    # Ответы, которые человек только что ввёл, надо запомнить: иначе на ноде
    # без install.conf их придётся вводить заново при каждой следующей правке.
    save_state || true
    return 0
}

# Передеплой из меню — с вопросом о версии: так ноду и откатывают, и возвращают
comp_node_menu() {
    ask_node_version
    comp_node
}

# Из меню ключ спрашиваем на месте: в полной установке его спросили заранее
comp_agent_menu() {
    ask_agent_key
    comp_agent
}

# Пункт 8 делает два шага подряд — оборачиваем, чтобы тоже шло через menu_step
comp_user_and_ssh() {
    local rc=0 was="$SSH_PORT"
    SSH_PARAMS_ASKED=""   # выбран пункт меню — спрашиваем заново, даже второй раз за запуск
    comp_user || rc=1
    # В меню нет итогового отчёта: сгенерированный пароль показываем здесь
    if [[ "$ADMIN_PASS_SOURCE" == generated && -n "$ADMIN_PASS" ]]; then
        ui_kv "пароль $ADMIN_USER" "$ADMIN_PASS"
        ui_warn "сохраните его: показан один раз, нужен для аварийной консоли хостера"
        ADMIN_PASS=""; ADMIN_PASS_SOURCE="kept"
    fi
    if [[ "$rc" == 0 ]] && comp_ssh; then return 0; fi
    SSH_PORT="$was"       # порт не сменился — и запоминать новый нельзя
    return 1
}

# Порт или диапазон, который примет ufw: 8443, 8443/tcp, 1000:2000/udp
ufw_port_spec() {
    [[ "$1" =~ ^([0-9]+)(:([0-9]+))?(/(tcp|udp))?$ ]] || return 1
    local a="${BASH_REMATCH[1]}" b="${BASH_REMATCH[3]}" proto="${BASH_REMATCH[5]}"
    ssh_port_number "$a" || return 1
    [[ -z "$b" ]] && return 0
    ssh_port_number "$b" && (( a < b )) && [[ -n "$proto" ]] && return 0
    return 1
}

# Пункт 5 пишет правила ufw заново. Чужие правила сброс удалит — спрашиваем
comp_ufw_menu() {
    local own ans ports p bad
    own=$(ufw_foreign_rules)
    if [[ -n "$own" ]]; then
        echo "  В ufw есть правила, добавленные не установщиком. Сброс их удалит:"
        sed 's/^/    /' <<< "$own"
        echo "  Порты из ответа ниже откроются для всех адресов. Правила с «from» после"
        echo "  сброса верните командами из этого списка."
        while true; do
            read -ep "  Какие порты оставить открытыми, через пробел, например 8443/tcp 8443/udp (минус — никакие) [${UFW_EXTRA_PORTS:-никакие}]: " ports || ports=""
            bad=""
            [[ "$ports" == "-" ]] && break
            for p in $ports; do ufw_port_spec "$p" || bad+=" $p"; done
            [[ -z "$bad" ]] && break
            ui_warn "не похоже на порт:$bad"
        done
        read -ep "  Сбросить и записать правила заново? [y/N]: " ans || ans=""
        [[ "$ans" =~ ^[Yy]$ ]] || { echo "  Отменено, ничего не менял."; return 0; }
        if [[ "$ports" == "-" ]]; then UFW_EXTRA_PORTS=""
        elif [[ -n "$ports" ]]; then UFW_EXTRA_PORTS="$ports"; fi
    fi
    comp_ufw
}

# Диагностика из меню. Обязательно в подоболочке и обязательно внутри "if":
# rh_check штатно возвращает 1, когда нашла проблемы, и снимает себе set -e.
menu_check() {
    if ( rh_check "$@" ); then
        echo
        echo "Проблем не найдено."
    else
        echo
        echo "Найденное чинится пунктом 4 — он сам разберётся, что именно."
    fi
    return 0
}

# Починка из меню. NONINTERACTIVE НЕ выставляем: из меню починка обязана
# показать план и спросить подтверждение, иначе это кнопка вслепую.
menu_repair() {
    if run_repair; then
        echo
        echo "Проверить результат: пункт 3."
    else
        echo
        echo "Починка завершилась с ошибкой — подробности в $SETUP_LOG"
    fi
    return 0
}

# Пункт 4: сайт nginx и сертификат. Конфиг показывается целиком до записи —
# рядом с нодой может жить чужой сайт, и человек вправе видеть, что пишется.
comp_web_menu() {
    ask_site || return 1
    ask_cert_mode
    ask_panel_ip || return 1
    ask_node_label || return 1
    local f ans
    f=$(web_site_file)
    ui_section "Конфиг, который будет записан в $f"
    web_render_site | sed 's/^/    /'
    if [[ -f "$f" ]]; then
        ui_section "Отличия от текущего"
        diff -u "$f" <(web_render_site) | sed 's/^/    /' || true
    fi
    echo
    read -ep "  Записать конфиг и настроить сертификат? [y/N]: " ans || ans=""
    [[ "$ans" =~ ^[Yy]$ ]] || { echo "  Отменено, ничего не записано."; return 0; }
    comp_web_site && comp_cert
}

# Пункт 22: строка ключа этой ноды для панели — когда её надо добавить заново
show_panel_line() {
    get_server_ip || true
    ask_node_label || return 1
    if ! node_pull_panel_line >/dev/null 2>&1; then
        echo "  Ключа ноды нет ($NODE_PULL_DIR/key) — настройте node-pull пунктом 4."
        return 1
    fi
    echo "  На сервере панели:"
    printf "  echo '%s' | sudo tee -a /var/lib/node-pull/.ssh/authorized_keys\n" "$(node_pull_panel_line)"
    echo "  Потом здесь: sudo node-pull"
    return 0
}

components_menu() {
    while true; do
        ui_title "Компоненты" "доустановить или переустановить по одному"
        echo "--- Нода ---"
        echo " 3) Нода: переустановить контейнер или сменить версию"
        echo "15) Нода: обновить образ          16) Статус ноды"
        echo "30) Ядро Xray: выбрать сборку и версию, обновить или откатить"
        echo "25) Geo-базы Loyalsoldier          2) Docker"
        echo "--- Сайт и сертификат ---"
        echo " 4) Сайт nginx и сертификат (покажет конфиг и спросит)"
        echo "22) Строка ключа ноды для панели (node-pull)"
        echo "--- Защита сервера ---"
        echo " 5) Фаервол UFW и блокировка торрентов"
        echo "28) Фильтр сетей сканеров"
        echo " 8) Учётка и вход по SSH           12) fail2ban"
        echo "13) Автообновления безопасности    24) Учётка ИИ-агента"
        echo "--- Сеть и система ---"
        echo " 6) Параметры ядра (sysctl)        10) MTU"
        echo " 7) Swap                           14) Ротация логов"
        echo "21) Время UTC                      20) Обновить систему и перезагрузить"
        echo "33) Чистка зависших соединений (FIN-WAIT-2)"
        echo "--- Дополнительные выходы для Xray ---"
        echo " 1) Cloudflare WARP                32) Сторож WARP"
        echo "26) warp-native                    27) Psiphon"
        echo "--- Уведомления и мониторинг ---"
        echo "11) Telegram-уведомления           29) Прокси-клиент для уведомлений"
        echo "31) Метрики для remnawave-monitoring"
        echo "--- Замеры (сторонние скрипты) ---"
        echo "17) bench.sh   18) ipregion   19) censorcheck   9) Speedtest"
        echo "  0) Назад"
        printf '\n'; read -ep "  Выбор: " c
        case "$c" in
             1) menu_step "Cloudflare WARP"      comp_warp ;;
             2) menu_step "Docker"               comp_docker ;;
             3) menu_step "Нода (передеплой)"    comp_node_menu ;;
             4) menu_step "Сайт и сертификат" comp_web_menu ;;
             5) menu_step "UFW + торренты"       comp_ufw_menu ;;
             6) menu_step "Sysctl-тюнинг"        comp_sysctl ;;
             7) menu_step "Swap"                 comp_swap ;;
             8) menu_step "Юзер + SSH-харденинг" comp_user_and_ssh ;;
             9) menu_step "Speedtest"            comp_speedtest ;;
            10) menu_step "MTU"                  comp_mtu ;;
            11) menu_step "Telegram-уведомления" comp_telegram ;;
            12) menu_step "fail2ban"             comp_fail2ban ;;
            13) menu_step "Автообновления"       comp_autoupdates ;;
            14) menu_step "Защита диска"         comp_disk ;;
            15) menu_step "Обновление ноды"      comp_node_update ;;
            16) menu_step "Статус ноды"          node_status ;;
            17) menu_step "bench.sh"             run_bench ;;
            18) menu_step "ipregion"             run_geo ;;
            19) menu_step "censorcheck"          run_censor ;;
            20) menu_step "Обновление системы"   comp_os_update ;;
            21) menu_step "Время UTC"            comp_time ;;
            22) menu_step "Строка для панели"    show_panel_line ;;
            24) menu_step "Учётка ИИ-агента"      comp_agent_menu ;;
            25) menu_step "Geo-базы"              comp_geodata ;;
            26) menu_step "warp-native"           comp_warp_native_menu ;;
            27) menu_step "Psiphon"               comp_psiphon_menu ;;
            28) menu_step "Фильтр сетей" comp_rkn_block_menu ;;
            29) menu_step "Прокси-клиент для уведомлений" comp_xray_client_menu ;;
            30) menu_step "Ядро Xray ноды"         comp_xray_fork_menu ;;
            31) menu_step "Метрики для мониторинга" comp_egressmon ;;
            32) menu_step "Сторож WARP"            comp_warpwatch ;;
            33) menu_step "Чистка зависших соединений" comp_finwait ;;
             0) return ;;
             *) echo "Нет такого пункта." ;;
        esac
    done
}

main_menu() {
    while true; do
        ui_title "Установщик ноды Remnawave" "установка, диагностика, починка"
        echo " 1) Установить ноду (чистый сервер)"
        echo " 2) Доустановить/переустановить компонент"
        echo " 3) Диагностика — что не так с этой нодой (ничего не меняет)"
        echo " 4) Починка по итогам диагностики"
        echo " 5) Диагностика и связь с панелью (забор сертификата, node-pull)"
        echo " 0) Выход"
        printf '\n'; read -ep "  Выбор: " m
        case "$m" in
            1) full_install || true ;;   # остановка уже объяснена, меню живёт дальше
            2) components_menu ;;
            3) menu_check ;;
            4) menu_repair ;;
            5) menu_check --deep ;;
            0) exit 0 ;;
            *) echo "Нет такого пункта." ;;
        esac
    done
}
