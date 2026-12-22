# Menu, diagnostics and repair

```bash
sudo bash setup.sh
```

| Item | What it does | Changes the server |
|---|---|---|
| 1. Install the node | all steps in order, then a reboot | yes, everything |
| 2. Components | one part of your choice | yes, that part |
| 3. Diagnostics | checks the node and prints problems | no |
| 4. Repair | shows a plan, asks, fixes | yes, after you agree |
| 5. Diagnostics and panel link | same as 3, plus whether the panel serves the certificate to this node | no |

Without the menu:

```bash
sudo bash setup.sh --check       # diagnostics
sudo bash setup.sh --repair      # repair without questions
sudo bash setup.sh --rkn-block   # network filter only
bash setup.sh --help             # all commands
```

Item 1 is meant for a clean server: it resets the ufw rules and recreates the container. On a working node use items 2, 3 and 4.

## Diagnostics

Checks SSH, the firewall, the container, the node port, the core and databases, the site, certificate expiry, notifications, disk and memory. Changes nothing. The separate file `check.sh` does the same.

A warning about CPU flags means the hoster did not pass them to the virtual machine: without `aes` and `pclmulqdq`, or `avx2` and `bmi2`, encryption loads the CPU more. Only the hoster can fix it; ask for CPU type `host`.

## Repair

It prints a plan first. Answers: `y` for everything, `s` for one by one, `N` to cancel. It fixes only what is on this list:

- permissions of files with secrets;
- SSH access, if root or passwords are open;
- the account's access to Docker;
- notifications;
- the node-pull script and timer;
- geo databases in the old layout (the node is recreated, about 10 seconds of downtime);
- the stock nginx site that prevents a start without IPv6.

Repair does not touch the firewall or the node's site and does not reboot.

## Components

| Section | Items |
|---|---|
| Node | 3 reinstall or change version, 15 update, 16 status, 30 Xray core, 25 geo databases, 2 Docker |
| Site and certificate | 4 site and certificate, 22 key line for the panel |
| Server hardening | 5 firewall, 28 network filter, 8 account and SSH, 12 fail2ban, 13 auto-updates, 24 AI agent account |
| Network and system | 6 kernel settings, 10 MTU, 7 swap, 14 log rotation, 21 time, 20 update the system, 33 connection cleanup |
| Extra egresses | 1 WARP, 32 WARP watchdog, 26 warp-native, 27 Psiphon |
| Notifications and monitoring | 11 Telegram, 29 proxy client, 31 metrics for monitoring |
| Benchmarks | 17 bench.sh, 18 ipregion, 19 censorcheck, 9 Speedtest |

Item 8 changes the SSH port: it opens the new port in the firewall and points fail2ban at it. The old port stays open until you check the login and close it with the command the script prints. If something fails, the previous SSH settings come back.

Item 5 writes the ufw rules from scratch. If ufw has rules of your own, it lists them and asks before removing them.
