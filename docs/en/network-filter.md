# Network filter

Servers with a public address are scanned all the time. The filter drops new incoming connections from networks named in public lists, and the server does not answer them.

## What is dropped

Lists from [shadow-netlab/traffic-guard-lists](https://github.com/shadow-netlab/traffic-guard-lists), about 2900 IPv4 networks in total:

| List | What it holds |
|---|---|
| `government_networks` | networks of government bodies |
| `antiscanner` | scanner networks |
| `skipa` | networks of the CyberOK Skipa scanner; fallback source: [CyberOK_Skipa_ips](https://github.com/tread-lightly/CyberOK_Skipa_ips) |

Only **new incoming** connections are dropped. Replies to connections the server opened itself pass through.

Neither the site nor SSH opens from these networks. If you or your users work from there, add an exception or turn the filter off.

## Exceptions

The panel's IP is never blocked. Put other addresses into `/etc/remnawave-node-setup/rkn-allow.txt`, one per line, and apply:

```bash
sudo rkn-block
```

At install time they can be set in `RKN_ALLOW`. If a proxy sits in front of the server, add its networks: connections come from it.

## Updates

Once a day, at 02:30 UTC plus up to an hour. If a list fails to download, is suspiciously short or holds a network wider than /16, the previous set stays and a warning goes to Telegram. After a reboot the set is restored from a saved copy before the firewall starts.

## Log

```bash
sudo rkn-block --stats      # how many were dropped, frequent addresses and ports
sudo rkn-block --stats 6    # over 6 hours
sudo rkn-block --print      # what would go into the set, without changes
```

At most 10 entries a minute are logged, so this is a sample. `/var/log/rkn-block.log` is kept for 14 days. Without rsyslog use `journalctl -k -g RKN-BLOCK`.

## Turn on and off

Menu item 2 → 28. On a server without a node but with ufw enabled: `sudo bash setup.sh --rkn-block`.
