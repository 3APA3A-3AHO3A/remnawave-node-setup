# Overview

`remnawave-node-setup` turns a clean Debian or Ubuntu server into a node of a [Remnawave](https://docs.rw) panel. It is a single bash script: the server needs neither git nor the repository. The installer speaks Russian, so these pages translate its menu and questions.

## What you get

- **A node** in a Docker container. The panel connects to it on port 2222, which is closed to everyone else.
- **A site** on your domain with a valid certificate.
- **A hardened server**: keys-only login, a firewall, bans for brute force, security updates.
- **Notifications** when the node goes down and when someone logs in.

Each part is described in [What gets installed and why](components.md).

## Where to start

1. Read [Install](install.md): what to prepare and what the script asks.
2. Pick a [certificate source](certificate.md). For a single node Let's Encrypt is the easiest.
3. Run the script. If something goes wrong, see [Troubleshooting](troubleshooting.md).

## What the script does not do

- It does not install the panel or change anything in it: you set up the profile and the node yourself.
- It sends no data to the author. It contacts package repositories, GitHub, Docker Hub, IP lookup services and whatever you turn on: Telegram, Let's Encrypt, Cloudflare.
- It contains nobody's domains, addresses or keys. Your answers stay on the server in `/etc/remnawave-node-setup/install.conf`, mode 600.

The server owner is responsible for following local law and the hoster's rules.
