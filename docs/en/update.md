# Updating

## The script

Download it again with the same command as for the install. It takes your previous answers from `/etc/remnawave-node-setup/install.conf`.

```bash
curl -fsSL https://raw.githubusercontent.com/3APA3A-3AHO3A/remnawave-node-setup/main/setup.sh -o setup.sh
sudo bash setup.sh
```

A new script changes nothing on the node by itself. To get a new version of a part, run its menu item.

## The node

Menu item 2 → 15. It updates the tag written in the compose file. To change the version or go back: item 2 → 3.

## Xray core

Menu item 2 → 30. Details: [Xray core](xray-core.md).

## The system

Security updates install themselves. Everything else: menu item 2 → 20, which ends with a reboot.
