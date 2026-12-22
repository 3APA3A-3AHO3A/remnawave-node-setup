# Сайт и сертификат

Сайту на вашем домене нужен действующий сертификат. Скрипт предлагает три источника. Сменить источник: меню, пункт 2 → 4.

| Источник | Когда подходит |
|---|---|
| Let's Encrypt | одна или несколько нод, у каждой свой домен |
| С панели (node-pull) | много нод и один сертификат на всех |
| Свой файл | сертификат выдаёт кто-то другой |

Пока настоящего сертификата нет, nginx работает с временным самоподписанным.

## Let's Encrypt

Скрипт ставит certbot и получает сертификат на все домены ноды. Обновляется он сам, таймером `certbot.timer`.

Что нужно:

- A-запись каждого домена указывает на этот сервер;
- порт 80 доступен из интернета: фаервол скрипт открывает сам, но проверьте сетевой экран хостера;
- перед доменом нет прокси, который не пропускает `/.well-known/acme-challenge/`.

Если сертификат не выдан, исправьте причину и повторите пункт 2 → 4. Не повторяйте много раз подряд: Let's Encrypt ограничивает число попыток.

Проверить обновление: `sudo certbot renew --dry-run`.

## С панели (node-pull)

На сервере панели лежит архив с сертификатом и сайтом. Нода забирает его по SSH своим ключом, который умеет только это и только со своего IP. Проверка раз в 6 часов и после загрузки.

### Подготовить панель (один раз)

На сервере панели, под root:

```bash
adduser --system --group --home /var/lib/node-pull --shell /bin/sh node-pull
install -d -o node-pull -g node-pull -m 700 /var/lib/node-pull/.ssh
```

Соберите архив. Внутри должны быть `ssl/fullchain.pem`, `ssl/privkey.pem` и `site/index.html`:

```bash
D=$(mktemp -d); mkdir -p $D/ssl $D/site
cp -L /etc/letsencrypt/live/example.com/{fullchain,privkey}.pem $D/ssl/
cp -r /var/www/site/. $D/site/
tar -czf /var/lib/node-pull/bundle.tar.gz -C $D ssl site
chown node-pull:node-pull /var/lib/node-pull/bundle.tar.gz
chmod 600 /var/lib/node-pull/bundle.tar.gz
rm -rf $D
```

Замените `example.com` и `/var/www/site` своими. Повторяйте сборку после каждого обновления сертификата, удобнее всего в deploy-hook certbot. Чтобы сертификат подошёл всем нодам, он должен быть wildcard.

Если в настройках SSH панели задан `AllowUsers`, добавьте туда `node-pull`.

### Подключить ноду

Готовая строка есть в отчёте установки, повторно её покажет меню, пункт 2 → 22:

```bash
# на сервере панели
echo 'restrict,from="IP_НОДЫ",command="/bin/cat /var/lib/node-pull/bundle.tar.gz" ssh-ed25519 AAAA... node-pull Node 1' \
  | sudo tee -a /var/lib/node-pull/.ssh/authorized_keys
# на ноде
sudo node-pull        # ответит «обновлено: сертификат сайт»
```

При установке скрипт спрашивает ключ сервера у самой панели и печатает его отпечаток. Сверьте его на панели: `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`. Чтобы не сверять вручную, впишите ключ в `PANEL_HOSTKEY` файла ответов.

## Свой файл

```bash
sudo install -m 644 fullchain.pem /etc/nginx/ssl/fullchain.pem
sudo install -m 600 privkey.pem /etc/nginx/ssl/privkey.pem
sudo nginx -t && sudo systemctl reload nginx
```

Следите за сроком сами. Диагностика предупредит, когда останется меньше 20 дней.

## Страница сайта

С Let's Encrypt и своим файлом скрипт кладёт простую страницу: макет, тексты и цвета выбираются случайно. Замените её своей: `/var/www/stub/index.html`. Уже лежащую страницу скрипт не трогает. При сертификате с панели сайт приходит в том же архиве, и правки на ноде будут заменены.

## Свой конфиг nginx

Встроенный конфиг подходит обычной ноде. Нужен другой — положите свой файл на сервер и укажите путь в `SITE_CONF` файла ответов. Скрипт проверит его через `nginx -t`, опубликует и сохранит копию в `/etc/remnawave-node-setup/site.conf`. Пока копия там, используется она: поправьте её и повторите пункт 2 → 4. Чтобы вернуть встроенный конфиг, удалите копию.

Сертификат лежит в `/etc/nginx/ssl/fullchain.pem` и `privkey.pem`. Для Let's Encrypt добавьте на порт 80 `location /.well-known/acme-challenge/` с `root /var/www/acme;`.
