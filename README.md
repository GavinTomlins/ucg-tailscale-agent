# Tailscale on a UniFi Cloud Gateway: a guide for people and agents

This guide turns a **UniFi Cloud Gateway** (UCG Ultra, Max, Fiber and other UniFi OS 2.x+ gateways) into a **Tailscale subnet router and exit node**. Once it's done, your phone or laptop can reach your home or office LAN from anywhere, and optionally send all its internet traffic out through that site.

It's built to run with an AI coding agent such as OpenCode, Claude Code, Codex or Cursor, including small **local models** like Qwen. You can also follow it by hand. The agent runs one checked step at a time. You handle anything that involves a password or a login.

> **Unofficial.** This project isn't affiliated with Ubiquiti or Tailscale. It wraps the community package [SierraSoftworks/tailscale-unifi](https://github.com/SierraSoftworks/tailscale-unifi). Use it at your own risk, and always run it from the gateway's LAN.

## What you get

- Tailscale installed under `/data/tailscale`. It survives reboots and firmware updates: a systemd timer reinstalls it if an update wipes it.
- Kernel (TUN) networking, so subnet routing actually works. The userspace mode fails without any error message.
- Real client IPs on your LAN (`--snat-subnet-routes=false`), and the gateway ignores routes from other sites (`--accept-routes=false`).
- A pinned, checksum-verified upstream release. Nothing is downloaded from GitHub on the gateway itself.

## Requirements

- A UniFi Cloud Gateway on UniFi OS 2.x or later, with SSH turned on in **Settings → Control Plane → Console**.
- A macOS or Linux workstation on the gateway's LAN with `bash`, `ssh`, `curl` and `awk`.
- A Tailscale account.

## Quick start with an agent

```bash
git clone https://github.com/GavinTomlins/ucg-tailscale-agent.git
```

```bash
cd ucg-tailscale-agent
```

Start your agent in this folder (for example `opencode`) and tell it:

> Set up Tailscale on this site's UCG following AGENTS.md.

If your agent is somewhere else, you can just give it the repository URL with this prompt. It will clone the repo first:

> Follow https://github.com/GavinTomlins/ucg-tailscale-agent/blob/main/AGENTS.md to set up Tailscale on this site's UniFi gateway.

The agent reads [AGENTS.md](AGENTS.md) and works through [docs/agent-guide.md](docs/agent-guide.md). It stops whenever it needs you to:

1. turn on SSH and set its password in the UniFi UI
2. run `ssh-copy-id` once, typing the password yourself
3. choose which subnets to share, a hostname, and whether to offer an exit node
4. open a Tailscale login link and click **Connect**
5. approve the routes and disable key expiry in the Tailscale admin console, unless you use the [tag-based auto-approval](docs/tailscale-policy-example.md)
6. test from a phone on mobile data

Expect about 15–20 minutes in total.

## Doing it by hand

Follow [docs/agent-guide.md](docs/agent-guide.md) yourself, running `scripts/ucg-tailscale.sh <step>` at each AGENT step. Run `scripts/ucg-tailscale.sh help` to list the steps.

## Security model

- **No secrets pass through the agent.** The script never handles passwords, auth keys or login codes, and the agent guide forbids it.
- **Pinned and verified.** The installer is pinned to an upstream commit and the package to a release tag, and both are checked against SHA-256 hashes stored in the script. The package is checked again on the gateway before it's installed. Run `scripts/ucg-tailscale.sh pins` to see the current pins.
- **Validated inputs.** IP addresses, subnets, hostnames and tags are checked before they're placed in any remote command.
- **Upstream review.** I reviewed the pinned release (v3.3.11) before publishing. No obfuscation, telemetry or callbacks to anyone other than Tailscale were found. What it does, which you should know about:
  - At install, and daily if auto-update is on, it contacts only `pkgs.tailscale.com` (Tailscale's signed apt repository, with signature checks left on).
  - **Auto-update is on by default.** It installs new Tailscale versions daily and restarts `tailscaled`. To turn it off, set `TAILSCALE_AUTOUPDATE="false"` in `/data/tailscale/tailscale-env`, then run `/data/tailscale/manage.sh install!`.
  - It adds `/data/on_boot.d/10-tailscaled.sh`, Tailscale's apt source and keyring, and systemd units that retry the install every 5 minutes until it succeeds.
  - Its optional `manage.sh cert install-unifi` feature, which this guide **doesn't** use, rewrites UniFi's certificate config and database and restarts `unifi-core`.

## Tested on

| Gateway | UniFi OS | Package | Tailscale | Date |
|---|---|---|---|---|
| UCG Ultra | 6.0.19 | v3.3.11 | 1.104.7 | 2026-11 |

Has it worked on another model? Please open a PR adding a row.

## Repository layout

| Path | Purpose |
|---|---|
| `AGENTS.md` / `CLAUDE.md` | Entry point that agent tools load automatically |
| `docs/agent-guide.md` | The step-by-step procedure, with hard rules and troubleshooting |
| `scripts/ucg-tailscale.sh` | Helper script that prints one result word per step |
| `docs/tailscale-policy-example.md` | Optional: auto-approve routes and exit node using a tag |
| `docs/site-record-template.md` | Template for recording each site (saved to git-ignored `sites/`) |
| `docs/maintaining.md` | How to move to a new upstream release safely |

## Credits

- [SierraSoftworks/tailscale-unifi](https://github.com/SierraSoftworks/tailscale-unifi) (MIT), which does the actual install and keeps Tailscale in place across firmware updates.
- [Tailscale on a UniFi gateway](https://maiis.me/notes/tailscale-ucg-fiber/) by Emmanuel Vuignier, which explains the TUN-mode and SNAT settings.

## License

MIT. See [LICENSE](LICENSE).
