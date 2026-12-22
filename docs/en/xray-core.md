# Xray core

The `remnawave/node` image already contains Xray, and the basic set runs on it. A separate core is for running another version or build without changing the node version.

| Source | What it is |
|---|---|
| [XTLS/Xray-core](https://github.com/XTLS/Xray-core) | official releases |
| [Medium1992/Xray-core-fork](https://github.com/Medium1992/Xray-core-fork) | a fork with HTTP/2 changes for XHTTP; the full set installs it |
| [Jolymmiles/Xray-core](https://github.com/Jolymmiles/Xray-core) | another fork |

Forks are made by third-party authors. Use them if you trust the author and know why you need the build.

## Change or update

Menu item 2 → 30: pick a source, then a release from the list, or type a tag. The script checks the SHA-256 against the release, makes sure the file runs and recreates the container. That is about 10 seconds of downtime.

Reinstalling the node does not change the core.

## Roll back

Choose `r` in the same item. The previous core is kept in `/opt/remnanode/xray.prev`; a rollback can itself be undone.

## Return to the core from the image

Set `XRAY_FORK=n` in `/etc/remnawave-node-setup/install.conf`, then menu item 2 → 3.
