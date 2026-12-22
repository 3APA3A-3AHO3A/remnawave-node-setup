# ──────────────────────────────────────────────────────────────
#  Метрики ноды для мониторинга (remnawave-monitoring)
#  Скрипты проверки выходов (rwmon-egress) и возраста geo-баз
#  (rwmon-geodata) живут в репозитории мониторинга: одна копия вместо двух.
#  Здесь — только загрузка и запуск его node/install.sh. Пути и имена метрик
#  те же, что были у прежних скриптов: на настроенных нодах ничего менять
#  не нужно.
# ──────────────────────────────────────────────────────────────

EGRESSMON_URL="https://raw.githubusercontent.com/3APA3A-3AHO3A/remnawave-monitoring/main/node/install.sh"
# Нужен 30-state и 94-check
# shellcheck disable=SC2034
EGRESSMON_CRON="/etc/cron.d/rwmon-egress"

# Файл ответов без INSTALL_MONITOR — как раньше: ставить
egressmon_wanted() {
    [[ "${INSTALL_MONITOR:-y}" =~ ^[Yy]$ ]] && return 0
    return 1
}

# Фаервол скрипту не доверяем (--no-firewall): правило для 9100 ставит comp_ufw,
# который сбрасывает ufw и пишет его заново.
comp_egressmon() {
    echo ">>> Метрики ноды для мониторинга (remnawave-monitoring)..."
    local f rc=0
    f=$(mktemp)
    if ! curl -fsSL --retry 3 --max-time 60 "$EGRESSMON_URL" -o "$f" || ! head -1 "$f" | grep -q '^#!' || ! bash -n "$f" 2>/dev/null; then
        rm -f "$f"
        echo "  [СБОЙ] не скачался скрипт мониторинга ($EGRESSMON_URL). Повторить: меню, пункт 2 -> 31"
        return 1
    fi
    bash "$f" --no-firewall --warp-port "$WARP_PORT" --psiphon-port "$PSIPHON_PORT" --geo-dir "$GEODATA_DIR" \
        </dev/null >"$f.out" 2>&1 || rc=1
    sed 's/^/  /' "$f.out"
    rm -f "$f" "$f.out"
    [[ "$rc" -eq 0 ]] || { echo "  [СБОЙ] скрипт мониторинга завершился с ошибкой"; return 1; }
    INSTALL_MONITOR="y"
    return 0
}
