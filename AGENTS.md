# Agent instructions

This repository sets up Tailscale on UniFi Cloud Gateways (UCGs).

**Not inside a clone of this repository yet?** If you're reading this from a URL, clone it and move into the folder before doing anything else:

```bash
git clone https://github.com/GavinTomlins/ucg-tailscale-agent.git && cd ucg-tailscale-agent
```

Run every command below from the root of that clone, on a workstation that is on the gateway's LAN.

**To set up a gateway, follow [docs/agent-guide.md](docs/agent-guide.md) step by step.** Read its "Hard rules" section before you do anything.

- Make every change to the UCG through `scripts/ucg-tailscale.sh`. Run `scripts/ucg-tailscale.sh help` to see the subcommands.
- Never handle passwords, auth keys or login codes. The human operator does all of those steps.
- When a site is finished, record it in `sites/<site>.md`, starting from `docs/site-record-template.md`. The `sites/` folder is git-ignored; never commit it.
- If you change the pinned upstream version, follow [docs/maintaining.md](docs/maintaining.md). Never edit the checksums in the script to make an install pass.
