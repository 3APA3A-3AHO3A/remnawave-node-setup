# Install

## What to prepare

| What | Where to get it |
|---|---|
| A clean server | Debian or Ubuntu, at least 5 GB free, root access |
| Panel IP | the address of the server running Remnawave |
| `SECRET_KEY` | in the panel: Nodes → create a node → copy the key |
| A domain | its A record points to this server's IP |
| A public SSH key | on your computer: `ssh-keygen -t ed25519`, the line from `id_ed25519.pub` |
| A Telegram bot, optional | @BotFather issues the token; add the bot to the chat |

It is best to update and reboot the server first: `sudo apt update && sudo apt full-upgrade -y && sudo reboot`.

## Run

```bash
curl -fsSL https://raw.githubusercontent.com/3APA3A-3AHO3A/remnawave-node-setup/main/setup.sh -o setup.sh
sudo bash setup.sh
```

`sudo bash <(curl ...)` does not work: sudo closes that kind of temporary file.

The script opens inside tmux, so a dropped connection does not stop the install. To return: `sudo tmux attach -t node-setup`. The mouse wheel scrolls, `q` returns to input, hold Shift to select text.

Choose item 1 in the menu.

## Questions

| Step | What it asks | If you press Enter |
|---|---|---|
| 1. Panel and node | panel IP, `SECRET_KEY`, node name, image version | version: latest |
| 2. Site and certificate | domain, certificate source | Let's Encrypt |
| 3. SSH access | account, password, port, your key, AI agent key | `admin`, random password and port, no agent |
| 4. What to install | the set, connecting to monitoring | basic set, no monitoring |
| 5. Notifications | bot token, chat, topic, proxy | notifications on, token required |

**Site.** Xray listens on port 443 and the site answers on `127.0.0.1:9443`. For another layout use [your own nginx config](certificate.md#your-own-nginx-config).

**Sets:**

| Part | Basic | Full |
|---|---|---|
| Node, site, certificate, server hardening | yes | yes |
| Filter for scanner networks | yes | yes |
| WARP, warp-native, Psiphon, Speedtest | no | yes |
| Own geo databases, separate Xray core, metrics for monitoring | no | yes |

The third choice asks about each part. Any of them can be added later from the menu.

Then the script shows its plan. Until you say yes it does not change server settings: it may only install tmux and save your answers.

## After the install

The report stays on screen and in `/root/node-install-report.txt`. A generated password is shown once and never written to a file. You need it only for the hoster's emergency console.

1. Try the new login command from the report **without closing the old window**.
2. In the panel, set the node's address and port 2222, assign a config profile and enable the node.
3. In the profile's `realitySettings` set `target` to `127.0.0.1:9443`, `xver` to `1` and your domain in `serverNames`.
4. If the certificate comes from the panel, add the key line from the report there: [Site and certificate](certificate.md).
5. If you turned on your own geo databases, add the `geodata` block to the profile: it is printed in the install log, and menu item 2 → 25 shows it again.

## Unattended install

Copy [config.example.conf](https://github.com/3APA3A-3AHO3A/remnawave-node-setup/blob/main/config.example.conf), fill it in and put it on the server:

```bash
sudo chmod 600 /root/node.conf
sudo bash setup.sh /root/node.conf
```

The script asks for anything missing before it starts. The server reboots by itself at the end; `AUTO_REBOOT="n"` turns that off. Every line is described in [Settings](configuration.md).

This needs no terminal: you can start it from cron, with `ssh server '...'` or in the background. The install still runs in tmux: the output and the exit code go back to the caller, and you can watch it with `sudo tmux attach -t node-setup`. Without a terminal the script cannot ask, so fill in the whole file. If the connection drops, the install still finishes. With `AUTO_REBOOT="n"` its report stays in a tmux window for a day (`sudo tmux ls` shows the name); otherwise the server reboots and the window is gone. To run without tmux, set `RH_NO_TMUX=1`.

The answers file holds secrets: do not keep it in a repository.
