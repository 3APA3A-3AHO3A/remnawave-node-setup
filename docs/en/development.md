# Development

`setup.sh` and `check.sh` are built files; do not edit them by hand. The sources are in `lib/`, and `build.py` joins them in name order.

| Module | What it holds |
|---|---|
| `00-header.sh` | shell modes, help, paths and defaults |
| `05-ui.sh`, `06-spinner.sh` | appearance |
| `07-probes.sh` | read-only checks |
| `10-helpers.sh` | steps and the final report |
| `20-prompts.sh` | questions, sets, the plan screen |
| `30-state.sh` | saving answers, reading settings from the node |
| `40-system.sh` | swap, packages, sysctl, time, MTU, disk |
| `45-preflight.sh` | server checks, tmux, the lock against a second run |
| `50-security.sh` | accounts, SSH, ufw, fail2ban |
| `52-rknblock.sh` | network filter |
| `60-node.sh`, `61-xrayfork.sh`, `62-geodata.sh` | node container, Xray core, geo databases |
| `64-xrayclient.sh` | proxy client for notifications |
| `70-web.sh`, `71-page.sh`, `72-cert.sh` | site, its page, node-pull, certificate sources |
| `80-notify.sh` | notifications |
| `85-extras.sh`, `86-egress.sh` | WARP, warp-native, Psiphon, benchmarks |
| `87-egressmon.sh`, `88-warpwatch.sh`, `89-finwait.sh` | metrics for monitoring, WARP watchdog, connection cleanup |
| `90-install.sh` | order of install steps |
| `92-repair.sh`, `94-check.sh` | repair and diagnostics |
| `95-menu.sh`, `99-main.sh` | menu and entry point |

## Workflow

```bash
git config core.hooksPath .githooks   # once
# edit lib/
git add -A && git commit -m "..."     # the hook builds the files and runs the tests
```

Tests need no server: `bash tests/run-tests.sh`.

## Rules

- All questions come before the work: a step with `read` inside fails a test.
- Diagnostics change nothing; a test checks this too.
- Files the script writes to a server must stay compatible with nodes already set up. The script finds its own rules by the marks in them, so the marks do not change.
- `remnawave-notify` matches the reference `tests/remnawave-notify.ref`. Change one, update the other.
- Code, tests and examples hold no real domains, addresses or names: only `example.com` and `198.51.100.x`.
