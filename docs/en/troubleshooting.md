# Troubleshooting

Start with diagnostics: they change nothing and name the menu item for each problem.

```bash
sudo bash setup.sh --check
```

Full install log: `/var/log/node-setup.log`. New runs are appended.

## I cannot log in over SSH

- The port and the account are different; the command is in the report: `ssh -p PORT admin@IP`.
- Only keys work. Name the right one: `ssh -i path/to/key -p PORT admin@IP`.
- Check that the hoster's network firewall lets the new port through.
- Your address may be banned by fail2ban for a day or be in the [network filter](network-filter.md).

If nothing helps, log in through the hoster's console with the password from the report.

## The panel does not see the node

- Port 2222 is open to the panel's IP only. Check that the install used the address the panel goes out from: `sudo ufw status | grep 2222`.
- Is the container running: `sudo docker ps`; its log: `sudo docker logs --tail 50 remnanode`.
- `SECRET_KEY` must belong to this node. To change it, put the new one into `/opt/remnanode/docker-compose.yml` and `/etc/remnawave-node-setup/install.conf`, then `cd /opt/remnanode && sudo docker compose up -d`.

## The node is connected but Xray does not start

See `sudo docker logs --tail 50 remnanode`. Common causes:

- another program holds port 443: `sudo ss -ltnp | grep :443`;
- the profile refers to a missing geo database: menu item 2 → 25;
- an error in the profile itself.

## The certificate is not issued

- The domain must point to the server: `getent hosts your-domain`.
- Port 80 must be reachable from outside.
- The reason given by Let's Encrypt is in `/var/log/letsencrypt/letsencrypt.log`.

Then menu item 2 → 4. More: [Site and certificate](certificate.md).

## node-pull says «жду: на панели ещё нет строки ключа» (waiting: the panel has no key line yet)

This is normal on a new node: the timer ran before the key line was added on the panel. The report or menu item 2 → 22 shows the line. After adding it, run `sudo node-pull` on the node.

## node-pull says «панель не отдала набор» (the panel did not serve the bundle)

The panel has no key line for this node, or the node's IP or the panel's SSH key has changed. Menu item 2 → 22 shows the line.

## Notifications do not arrive

- The bot is in the chat and the supergroup id starts with `-100`.
- The server can open Telegram: `curl -m 10 https://api.telegram.org`. If not, set a proxy.
- Repeat the setup: menu item 2 → 11. The script shows Telegram's answer.

## The install stopped at packages

Usually apt is busy with an automatic update after the first boot. Wait a few minutes and run again. SSH access is not changed before this step.

## The connection dropped during the install

The install goes on. To return: `sudo tmux attach -t node-setup`.
