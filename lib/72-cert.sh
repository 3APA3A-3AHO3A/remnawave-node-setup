# ##########################################################################
#  СЕРТИФИКАТ
#  Откуда нода берёт сертификат сайта: Let's Encrypt, свой файл или набор
#  с панели (node-pull, см. 70-web)
# ##########################################################################

# CERT_MODE:
#   panel       — набор с панели через node-pull: один сертификат на все ноды
#   letsencrypt — certbot на самой ноде, проверка по HTTP (порт 80)
#   manual      — человек сам кладёт fullchain.pem и privkey.pem в /etc/nginx/ssl
# Пусто означает panel: так ставились все ноды до появления выбора.

CERT_NAME="remnawave-node"          # имя сертификата в certbot
LE_RENEWAL="/etc/letsencrypt/renewal"

cert_mode() {
    case "${CERT_MODE:-}" in
        letsencrypt|manual) echo "$CERT_MODE" ;;
        *) echo panel ;;
    esac
    return 0
}

# Имена, на которые нужен сертификат
cert_names() {
    echo "$STUB_NAMES"
    return 0
}

# Подгонка встроенного конфига сайта под источник сертификата
cert_site_filter() {
    local mode; mode=$(cert_mode)
    # Переход на сертификат панели: пока она его не отдала, Let's Encrypt должен
    # продлеваться — проверку на порту 80 оставляем
    [[ "$mode" == panel && -f "$LE_RENEWAL/$CERT_NAME.conf" ]] && mode=letsencrypt
    case "$mode" in
        letsencrypt)
            # certbot кладёт файл проверки в ACME_ROOT, отдаёт его порт 80
            awk -v root="$ACME_ROOT" '
                /приходят с панели: node-pull/ { print "# Сертификат: Let'"'"'s Encrypt (certbot), обновляется сам."; next }
                { print }
                /^[[:space:]]+server_name / && !done {
                    print ""
                    print "    location /.well-known/acme-challenge/ {"
                    print "        root " root ";"
                    print "    }"
                    done = 1
                }' ;;
        manual)
            sed -e 's/^# .*приходят с панели: node-pull.*$/# Сертификат кладёт владелец сервера./' ;;
        *) cat ;;
    esac
    return 0
}

# certbot зовёт этот скрипт после каждого обновления сертификата
cert_write_hook() {
    cat > "$CERT_HOOK" <<HOOK
#!/bin/bash
# Кладёт сертификат Let's Encrypt туда, откуда его читает nginx ноды.
# Запускает certbot после обновления; вручную — без аргументов.
set -eu
SRC=/etc/letsencrypt/live/$CERT_NAME
DST=$NGINX_SSL
OLD=\$(mktemp -d); trap 'rm -rf "\$OLD"' EXIT
install -d -m 755 "\$DST"
[ -f "\$DST/fullchain.pem" ] && cp -p "\$DST/fullchain.pem" "\$DST/privkey.pem" "\$OLD/"
install -m 644 "\$SRC/fullchain.pem" "\$DST/fullchain.pem"
install -m 600 "\$SRC/privkey.pem" "\$DST/privkey.pem"
if nginx -t >/dev/null 2>&1 && systemctl reload nginx; then exit 0; fi
[ -f "\$OLD/fullchain.pem" ] && cp -p "\$OLD/fullchain.pem" "\$OLD/privkey.pem" "\$DST/"
echo "nginx не принял новый сертификат, прежний возвращён" >&2
exit 1
HOOK
    chmod 755 "$CERT_HOOK"
    return 0
}

# Имена, которые не указывают на этот сервер (Let's Encrypt их не подтвердит)
cert_dns_mismatch() {
    local n
    [[ -n "${SERVER_IP:-}" ]] || return 0
    for n in $(cert_names); do
        getent ahostsv4 "$n" 2>/dev/null | awk '{print $1}' | grep -qxF "$SERVER_IP" || echo "$n"
    done
    return 0
}

# Продление Let's Encrypt выключаем, когда сертификат берётся из другого места:
# иначе certbot при продлении положил бы свой поверх. Настройку продления
# certbot не удаляем, а откладываем — на случай возврата.
cert_le_off() {
    local conf="$LE_RENEWAL/$CERT_NAME.conf"
    [[ -f "$conf" || -f "$CERT_HOOK" ]] || return 0
    [[ -f "$conf" ]] && mv -f "$conf" "$conf.off"
    rm -f "$CERT_HOOK"
    echo "  Продление Let's Encrypt для этой ноды выключено."
    return 0
}

comp_cert_le() {
    local n bad args=() back=""
    echo ">>> Сертификат Let's Encrypt для: $(cert_names)"
    [[ -n "${SERVER_IP:-}" ]] || get_server_ip || true
    bad=$(cert_dns_mismatch | tr '\n' ' ')
    [[ -z "$bad" ]] || echo "  [ВНИМАНИЕ] не указывает на ${SERVER_IP}: $bad— нужна A-запись в DNS"
    if ! command -v certbot >/dev/null 2>&1; then
        apt-get "${APT_WAIT[@]}" install -y certbot >>"$SETUP_LOG" 2>&1 \
            || { echo "  [СБОЙ] certbot не установился (см. $SETUP_LOG)"; return 1; }
    fi
    install -d -m 755 "$ACME_ROOT"
    cert_write_hook
    if [[ -f "$LE_RENEWAL/$CERT_NAME.conf.off" && ! -f "$LE_RENEWAL/$CERT_NAME.conf" ]]; then
        mv -f "$LE_RENEWAL/$CERT_NAME.conf.off" "$LE_RENEWAL/$CERT_NAME.conf"
        back=1
    fi
    for n in $(cert_names); do args+=(-d "$n"); done
    if ! certbot certonly --non-interactive --agree-tos --register-unsafely-without-email \
            --webroot -w "$ACME_ROOT" --cert-name "$CERT_NAME" --keep-until-expiring \
            --renew-with-new-domains --deploy-hook "$CERT_HOOK" "${args[@]}" >>"$SETUP_LOG" 2>&1; then
        echo "  [СБОЙ] сертификат не выдан. Проверьте, что имена указывают на этот сервер"
        echo "         и порт 80 открыт снаружи, затем: меню, пункт 2 -> 4."
        echo "         До этого сайт работает с прежним сертификатом. Причина: $SETUP_LOG"
        [[ -z "$back" ]] || cert_le_off
        return 1
    fi
    "$CERT_HOOK" || { echo "  [СБОЙ] сертификат получен, но не встал в nginx"; return 1; }
    systemctl enable --now certbot.timer >>"$SETUP_LOG" 2>&1 || true
    node_pull_off
    echo "  Сертификат получен и подключён, обновляться будет сам (certbot.timer)."
    return 0
}

# Шаг после сайта: сертификат из выбранного источника
comp_cert() {
    case "$(cert_mode)" in
        letsencrypt) comp_cert_le || return 1 ;;
        manual)
            node_pull_off
            cert_le_off
            echo "  Положите сертификат в $NGINX_SSL/fullchain.pem и privkey.pem (600), затем: systemctl reload nginx" ;;
        *)
            comp_node_pull || return 1
            if [[ -z "${NODE_PULL_PENDING:-}" ]]; then
                cert_le_off
            elif [[ -f "$LE_RENEWAL/$CERT_NAME.conf" ]]; then
                echo "  До этого работает и продлевается прежний сертификат Let's Encrypt."
                echo "  Когда панель отдаст набор, повторите пункт 2 -> 4 — продление выключится."
            fi ;;
    esac
    return 0
}
