<p align="center">
  <img src="docs/images/icon.svg" width="96" height="96" alt="Gateway joined to a Tailscale mesh">
</p>

# Tailscale on a UniFi Cloud Gateway: a guide for people and agents

This guide turns a **UniFi Cloud Gateway** (UCG Ultra, Max, Fiber and other UniFi OS 2.x+ gateways) into a **Tailscale subnet router and exit node**. Once it's done, your phone or laptop can reach your home or office LAN from anywhere, and optionally send all its internet traffic out through that site.

It's built to run with an AI coding agent such as OpenCode, Claude Code, Codex, Cursor, Kiro, Kimi or Gemini CLI, including small **local models** like Qwen. You can also follow it by hand. The agent runs one checked step at a time. You handle anything that involves a password or a login.

> **Unofficial.** This project isn't affiliated with Ubiquiti or Tailscale. It wraps the community package [SierraSoftworks/tailscale-unifi](https://github.com/SierraSoftworks/tailscale-unifi). Use it at your own risk, and always run it from the gateway's LAN.

## What you get

- Tailscale installed under `/data/tailscale`. It survives reboots and firmware updates: a systemd timer reinstalls it if an update wipes it.
- Kernel (TUN) networking, so subnet routing actually works. The userspace mode fails without any error message.
- Real client IPs on your LAN (`--snat-subnet-routes=false`), and the gateway ignores routes from other sites (`--accept-routes=false`).
- A pinned, checksum-verified upstream release. Nothing is downloaded from GitHub on the gateway itself.

## Requirements

- A UniFi Cloud Gateway on UniFi OS 2.x or later, with SSH turned on in **Settings → Control Plane → Console** for the setup. You turn it off again at the end.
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
7. turn SSH off again once everything works

Expect about 15–20 minutes in total.

## Agent compatibility

Every tool below ends up reading `AGENTS.md`: either directly, or through the one-line `CLAUDE.md` / `GEMINI.md` pointers.

| Agent | File it reads here | Setup needed | Runs local models (e.g. Qwen) |
|---|---|---|---|
| [OpenCode](https://opencode.ai/docs/rules/) | `AGENTS.md` | None | Yes (Ollama, LM Studio and others) |
| [Claude Code](https://code.claude.com/docs/en/memory) | `CLAUDE.md` → imports `AGENTS.md` | None | No |
| Codex (OpenAI) | `AGENTS.md` | None | Yes, via its OSS / Ollama mode |
| Cursor | `AGENTS.md` | None | No |
| [Kiro](https://kiro.dev/docs/steering/) | `AGENTS.md`, always-included steering | None | No |
| [Kimi Code CLI](https://www.kimi.com/help/kimi-code/cli-customization) | `AGENTS.md` | None | Not checked |
| [Gemini CLI](https://geminicli.com/docs/cli/gemini-md/) | `GEMINI.md` → imports `AGENTS.md` | None | No |
| [GitHub Copilot](https://docs.github.com/en/copilot/how-tos/configure-custom-instructions/add-repository-instructions) (coding agent, VS Code) | `AGENTS.md` | None | Not checked |
| [Windsurf / Devin Desktop](https://docs.devin.ai/desktop/devin-local/customizations) | `AGENTS.md`, always-on rule | None | Not checked |
| [Roo Code](https://roocodeinc.github.io/Roo-Code/features/custom-instructions) | `AGENTS.md` | None (`roo-cline.useAgentRules` is on by default) | Yes |
| [Cline](https://docs.cline.bot/customization/cline-rules) | `AGENTS.md`, a detected rule | Check that it's switched on in the Rules panel | Yes |
| [Aider](https://aider.chat/docs/usage/conventions.html) | Doesn't read it automatically | Start with `aider --read AGENTS.md`, or add `read: AGENTS.md` to `.aider.conf.yml` | Yes |
| Zed, Jules, goose, Warp, Amp, Junie, Factory, Kilo Code, Augment and others | `AGENTS.md`, according to [agents.md](https://agents.md) | Not checked | Varies |
| Anything else | No file needed | Give it the prompt with the AGENTS.md URL from [Quick start](#quick-start-with-an-agent) | n/a |

None of these has run the full guide from start to finish against a gateway yet; the first install was done step by step in Claude Code. If you run it with one of these tools, please open a PR saying how it went, and note which model you used.

The local-model column means the tool can run against a model on your own machine (via Ollama, LM Studio and similar). For a local model such as Qwen, use a tool marked **Yes**. Pick a model that handles tool calls reliably, because the guide relies on the agent running one command and reading its result before moving on.

## Doing it by hand

Follow [docs/agent-guide.md](docs/agent-guide.md) yourself, running `scripts/ucg-tailscale.sh <step>` at each AGENT step. Run `scripts/ucg-tailscale.sh help` to list the steps.

## Example session

This is what a run looks like from start to finish. The steps where you sign in or approve things happen in between and aren't shown.

<p align="center">
  <img src="docs/images/example-session.svg" alt="Example terminal session: gateway, key, preflight, fetch, install, verify, up and routes, each printing its result">
</p>

<details>
<summary>The same session as text</summary>

```console
$ scripts/ucg-tailscale.sh gateway
192.168.1.1
$ scripts/ucg-tailscale.sh key 192.168.1.1
KEY_OK
$ scripts/ucg-tailscale.sh preflight 192.168.1.1
firmware: 6.0.19
model: UniFi Cloud Gateway Ultra
FIRMWARE_OK
TUN_OK
$ scripts/ucg-tailscale.sh fetch
FETCH_OK SierraSoftworks/tailscale-unifi v3.3.11
$ scripts/ucg-tailscale.sh install 192.168.1.1
...
Tailscaled started successfully
$ scripts/ucg-tailscale.sh verify 192.168.1.1
MODE_TUN
TAILSCALE0_OK
FORWARD_OK
LOGGED_OUT
$ scripts/ucg-tailscale.sh up 192.168.1.1 192.168.1.0/24 ucg-home yes
To authenticate, visit:
    https://login.tailscale.com/a/1a2b3c4d5e6f
Success.
$ scripts/ucg-tailscale.sh routes 192.168.1.1
SELF ucg-home active_routes=192.168.1.0/24
$ scripts/ucg-tailscale.sh ssh-port 192.168.1.1
SSH_PORT_CLOSED
```

The last check runs after you've turned SSH off again (Step 11).

</details>

## Security model

- **No secrets pass through the agent.** The script never handles passwords, auth keys or login codes, and the agent guide forbids it.
- **Pinned and verified.** The installer is pinned to an upstream commit and the package to a release tag, and both are checked against SHA-256 hashes stored in the script. The package is checked again on the gateway before it's installed. Run `scripts/ucg-tailscale.sh pins` to see the current pins.
- **SSH only while you need it.** SSH is turned on just for the setup. Step 11 has you turn it off again, and has the agent confirm it with `ssh-port`. Tailscale keeps running and survives updates without SSH; you only turn it back on for maintenance.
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
| `AGENTS.md` | Entry point that most agent tools load automatically (OpenCode, Codex, Cursor, Kiro, Kimi) |
| `CLAUDE.md` / `GEMINI.md` | One-line pointers to `AGENTS.md` for Claude Code and Gemini CLI |
| `docs/agent-guide.md` | The step-by-step procedure, with hard rules and troubleshooting |
| `scripts/ucg-tailscale.sh` | Helper script that prints one result word per step |
| `docs/tailscale-policy-example.md` | Optional: auto-approve routes and exit node using a tag |
| `docs/site-record-template.md` | Template for recording each site (saved to git-ignored `sites/`) |
| `docs/maintaining.md` | How to move to a new upstream release safely |
| `docs/images/` | Icon and example-session graphic |

## Credits

- [SierraSoftworks/tailscale-unifi](https://github.com/SierraSoftworks/tailscale-unifi) (MIT), which does the actual install and keeps Tailscale in place across firmware updates.
- [Tailscale on a UniFi gateway](https://maiis.me/notes/tailscale-ucg-fiber/) by Emmanuel Vuignier, which explains the TUN-mode and SNAT settings.

## License

MIT. See [LICENSE](LICENSE).
