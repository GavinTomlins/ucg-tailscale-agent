# Agent instructions

This repository sets up Tailscale on UniFi Cloud Gateways (UCGs).

**To set up a gateway, follow [docs/agent-guide.md](docs/agent-guide.md) step by step.** Read its "Hard rules" section before you do anything.

- Make every change to the UCG through `scripts/ucg-tailscale.sh`. Run `scripts/ucg-tailscale.sh help` to see the subcommands.
- Never handle passwords, auth keys or login codes. The human operator does all of those steps.
- Write the record of each finished site to `sites/<site>.md`, starting from `docs/site-record-template.md`. That folder is git-ignored and must never be committed.
- If you change the pinned upstream version, follow [docs/maintaining.md](docs/maintaining.md). Never edit the checksums in the script just to make an install pass.
