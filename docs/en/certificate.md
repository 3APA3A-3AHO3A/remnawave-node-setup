# Site and certificate

The site on your domain needs a valid certificate. The script offers three sources. To change the source: menu item 2 → 4.

| Source | When it fits |
|---|---|
| Let's Encrypt | one or several nodes, each with its own domain |
| From the panel (node-pull) | many nodes with one certificate for all |
| Your own file | someone else issues the certificate |

Until there is a real certificate, nginx runs with a temporary self-signed one.

## Let's Encrypt

The script installs certbot and gets a certificate for all of the node's domains. The `certbot.timer` timer renews it.

What is needed:

- the A record of every domain points to this server;
- port 80 is reachable from the internet: the script opens the firewall, but check the hoster's network firewall;
- no proxy in front of the domain that blocks `/.well-known/acme-challenge/`.

If the certificate is not issued, fix the cause and repeat item 2 → 4. Do not retry many times in a row: Let's Encrypt limits attempts.

Check renewal: `sudo certbot renew --dry-run`.

## From the panel (node-pull)

The panel server holds an archive with the certificate and the site. The node fetches it over SSH with a key that can do only that, and only from the node's IP. It checks every 6 hours and after boot.

### Prepare the panel (once)

On the panel server, as root:

```bash
adduser --system --group --home /var/lib/node-pull --shell /bin/sh node-pull
install -d -o node-pull -g node-pull -m 700 /var/lib/node-pull/.ssh
```

Build the archive. It must contain `ssl/fullchain.pem`, `ssl/privkey.pem` and `site/index.html`:

```bash
D=$(mktemp -d); mkdir -p $D/ssl $D/site
cp -L /etc/letsencrypt/live/example.com/{fullchain,privkey}.pem $D/ssl/
cp -r /var/www/site/. $D/site/
tar -czf /var/lib/node-pull/bundle.tar.gz -C $D ssl site
chown node-pull:node-pull /var/lib/node-pull/bundle.tar.gz
chmod 600 /var/lib/node-pull/bundle.tar.gz
rm -rf $D
```

Replace `example.com` and `/var/www/site` with your own. Rebuild after every certificate renewal, best in a certbot deploy hook. To suit all nodes the certificate must be a wildcard.

If the panel's SSH settings use `AllowUsers`, add `node-pull` there.

### Connect the node

The ready line is in the install report; menu item 2 → 22 shows it again:

```bash
# on the panel server
echo 'restrict,from="NODE_IP",command="/bin/cat /var/lib/node-pull/bundle.tar.gz" ssh-ed25519 AAAA... node-pull Node 1' \
  | sudo tee -a /var/lib/node-pull/.ssh/authorized_keys
# on the node
sudo node-pull        # answers «обновлено: сертификат сайт» (updated: certificate, site)
```

During the install the script asks the panel for its host key and prints the fingerprint. Compare it on the panel: `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`. To avoid comparing by hand, put the key into `PANEL_HOSTKEY` in the answers file.

## Your own file

```bash
sudo install -m 644 fullchain.pem /etc/nginx/ssl/fullchain.pem
sudo install -m 600 privkey.pem /etc/nginx/ssl/privkey.pem
sudo nginx -t && sudo systemctl reload nginx
```

Watch the expiry date yourself. Diagnostics warn when 20 days or less are left.

## The site page

With Let's Encrypt or your own file the script puts a simple page there: the layout, texts and colours are picked at random. Replace it with yours: `/var/www/stub/index.html`. A page that is already there is left alone. With a certificate from the panel the site comes in the same archive, and edits made on the node are replaced.

## Your own nginx config

The built-in config suits an ordinary node. If you need another one, put your file on the server and set its path in `SITE_CONF` of the answers file. The script checks it with `nginx -t`, publishes it and keeps a copy in `/etc/remnawave-node-setup/site.conf`. While the copy is there, it is the one used: edit it and repeat item 2 → 4. Delete the copy to go back to the built-in config.

The certificate is in `/etc/nginx/ssl/fullchain.pem` and `privkey.pem`. For Let's Encrypt add `location /.well-known/acme-challenge/` with `root /var/www/acme;` on port 80.
