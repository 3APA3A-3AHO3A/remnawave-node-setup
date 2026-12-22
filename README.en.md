<p align="center">
  <img src="docs/banner.en.svg" alt="remnawave-node-setup — a Remnawave node installer: from a clean VPS to a ready node" width="100%">
</p>

<p align="center">
  <a href="https://github.com/3APA3A-3AHO3A/remnawave-node-setup/actions/workflows/ci.yml"><img alt="tests" src="https://img.shields.io/github/actions/workflow/status/3APA3A-3AHO3A/remnawave-node-setup/ci.yml?branch=main&label=tests"></a>
  <a href="https://docs.rw"><img alt="Remnawave" src="https://img.shields.io/badge/Remnawave-node-0e8a9e"></a>
  <img alt="OS" src="https://img.shields.io/badge/Debian%20%7C%20Ubuntu-apt-e95420">
  <img alt="bash" src="https://img.shields.io/badge/bash-single%20file-3fb950">
</p>

<p align="center">
  <a href="docs/en/install.md">Install</a> &nbsp;·&nbsp; <a href="docs/en/README.md">Documentation</a> &nbsp;·&nbsp; <a href="docs/en/troubleshooting.md">Troubleshooting</a> &nbsp;·&nbsp; <a href="README.md">Русский</a>
</p>

This script prepares a clean server to work as a node of a [Remnawave](https://docs.rw) panel: it installs the node container, closes unneeded access, gets a certificate for the site and sets up notifications. After that it stays with the node: checks it, repairs common breakages and updates parts one at a time.

<p align="center">
  <img src="docs/demo.en.svg" alt="The screen before the install starts: node, site, certificate, SSH access, ports and extras" width="100%">
</p>

The installer speaks Russian; the picture is a translation.

## Features

- **A clear install.** Five steps with explanations, then one screen with everything that will be done. Server settings do not change until you say yes.
- **Server hardening.** SSH keys only, a firewall, fail2ban, security updates, a filter for scanner networks.
- **Your choice of certificate.** Let's Encrypt on the node, one certificate from the panel for all nodes, or your own file.
- **Only what you need.** The basic set installs the node and the hardening. WARP, Psiphon, geo databases and another Xray core are separate options.
- **Diagnostics and repair.** Diagnostics change nothing; repair shows its plan first.
- **Telegram notifications.** The node went down or came back, the server rebooted, someone logged in over SSH.
- **Unattended install.** An answers file sets up several nodes the same way.

## Quick start

You need:

- a clean Debian or Ubuntu server with at least 5 GB of free space;
- a working Remnawave panel and the node's `SECRET_KEY` (in the panel: Nodes → create a node);
- a domain that points to the server's IP;
- a public SSH key: password login is closed after the install.

On the server:

```bash
curl -fsSL https://raw.githubusercontent.com/3APA3A-3AHO3A/remnawave-node-setup/main/setup.sh -o setup.sh
sudo bash setup.sh
```

Choose item 1 (install the node) and answer the questions. If unsure, press Enter. At the end the script shows the login command and what is left to do in the panel.

> The install is meant for a clean server: it replaces the ufw rules, changes the SSH port and ends with a reboot. Update a working node from the menu, one part at a time.

## Documentation

| Page | About |
|---|---|
| [Install](docs/en/install.md) | Every step, the answers file, what to do in the panel |
| [What gets installed and why](docs/en/components.md) | Each part: purpose, location, how to turn it off |
| [Site and certificate](docs/en/certificate.md) | Let's Encrypt, certificate from the panel, your own file |
| [Settings](docs/en/configuration.md) | Every line of the answers file |
| [Menu, diagnostics and repair](docs/en/menu.md) | What each item does |
| [Network filter](docs/en/network-filter.md) | What is dropped, exceptions, the log |
| [Xray core](docs/en/xray-core.md) | The core from the image or a separate build, rollback |
| [Updating](docs/en/update.md) | The node, the script, the system |
| [Troubleshooting](docs/en/troubleshooting.md) | Common problems |
| [Development](docs/en/development.md) | Modules, build, tests |

License: [MIT](LICENSE).
