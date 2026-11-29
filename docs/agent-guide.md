# Agent guide: Tailscale on a UniFi Cloud Gateway

This guide makes a UniFi Cloud Gateway (UCG) a Tailscale **subnet router** and, optionally, an **exit node**. Devices on your tailnet can then reach the gateway's LANs from anywhere.

It's written so that an AI coding agent can follow it step by step, including small local models. A person can follow it just as well.

There are two roles:
- **AGENT** steps run the helper script.
- **HUMAN** steps are done by the operator, because they involve passwords, logins, or clicking in a web UI.

The agent hands each HUMAN step over and waits for the operator to say it's done.

---

## Hard rules

1. **Never type, set, store, print or ask for a password, auth key or login code.** That covers the UCG SSH password and the Tailscale login. All of those are HUMAN steps. If the human pastes a secret into the chat, don't repeat it, and tell them to change it.
2. **Run one helper command at a time.** Read its result word before you choose the next step. Don't chain steps together.
3. **Touch the UCG only through `scripts/ucg-tailscale.sh`.** Don't make up commands to run on the gateway. If a step fails in a way this guide doesn't cover, STOP and show the human the exact output.
4. **Never guess an IP address or subnet.** Get them from `gateway` and `networks`, then confirm them with the human.
5. **Don't retry SSH logins in a loop.** About 5 failed passwords lock root out for a few minutes. See [Troubleshooting](#troubleshooting).
6. **Don't change settings in the UniFi UI or the Tailscale admin console yourself.** Tell the human exactly what to click.
7. **Work from the UCG's own LAN.** Never set it up over the tailnet or a VPN, because a mistake can cut off remote access.

## The helper script

Run every AGENT step as `scripts/ucg-tailscale.sh <subcommand> [args]` from the repository root. Each subcommand prints a CAPITALISED result word, such as `KEY_OK`. Branch on that word. Run `scripts/ucg-tailscale.sh help` to see the list.

`$IP` below means the UCG's LAN IP address.

---

## Step 1: find the UCG (AGENT, then HUMAN confirms)

```bash
scripts/ucg-tailscale.sh gateway
```

This prints the workstation's default gateway, which is normally the UCG. Ask the human to confirm it's the gateway they want to set up, and use their answer as `$IP`.

## Step 2: make sure SSH is on (AGENT)

```bash
scripts/ucg-tailscale.sh ssh-port $IP
```

- `SSH_PORT_OPEN`: go to Step 3.
- `SSH_PORT_CLOSED`: hand over **HUMAN 2a**, then run this again.

**HUMAN 2a: turn on SSH**
1. Open `https://$IP` in a browser. A certificate warning is normal: choose Advanced → Proceed.
2. Sign in, then go to **Settings (gear icon) → Control Plane → Console**.
3. Tick **SSH**. It only needs to stay on for the setup: Step 11 turns it off again.
4. Set a password made of **letters and numbers only**, at least 8 characters, and save it in your password manager.
5. Click **Enable**, then **Apply Changes** if that button is active.

> ⚠️ Use **Control Plane → Console → SSH**. Don't use **System → Advanced → Device SSH Authentication**: that setting is for adopted switches and access points, not the gateway. Mixing the two up is the most common reason the password "doesn't work".

## Step 3: get SSH key access (AGENT checks, HUMAN copies the key)

```bash
scripts/ucg-tailscale.sh key $IP
```

- `KEY_OK`: go to Step 4.
- `KEY_MISSING`: hand over **HUMAN 3a**, then run `key` again and expect `KEY_OK`.

**HUMAN 3a: copy your SSH key to the UCG.** Do this in your own terminal. You type the SSH password; the agent never sees it.

If you don't have an SSH key yet, create one:

```bash
ssh-keygen -t ed25519
```

Then copy it to the gateway:

```bash
ssh-copy-id root@$IP
```

When it works, the output ends with `Number of key(s) added: 1`. If you get `Permission denied`, **don't** retry straight away: go to [Troubleshooting](#troubleshooting).

## Step 4: preflight (AGENT)

```bash
scripts/ucg-tailscale.sh preflight $IP
```

Continue only if both `FIRMWARE_OK` and `TUN_OK` appear, and there are no `MISSING_TOOL` lines.

- `FIRMWARE_TOO_OLD`, `TUN_MISSING` or `MISSING_TOOL`: STOP and report. This guide doesn't cover those devices.
- `EXISTING_INSTALL`: Tailscale may already be installed. Run `verify` (Step 7) and tell the human what it shows before you reinstall anything.

## Step 5: choose subnets, hostname and exit node (AGENT lists, HUMAN decides)

```bash
scripts/ucg-tailscale.sh networks $IP
```

Each line shows a bridge interface, its subnet and the gateway address. Show the list to the human and ask:

1. **Which subnets should remote devices be able to reach?** The main LAN is usually `br0`. Leave out IoT and guest networks unless the human asks for them.
2. **What hostname should the UCG have on the tailnet?** For example `ucg-<site>`, using lowercase letters, digits and dashes.
3. **Should it be an exit node?** The usual answer is yes. Each device has to choose an exit node before it's used, so offering one costs nothing.
4. **Optional: a tag**, such as `tag:ucg`. Use one only if the tailnet's policy file is already set up for it (see `docs/tailscale-policy-example.md`). With a tag, the routes are approved automatically and the key never expires.

**Check for clashes.** If a chosen subnet is identical to one another site already advertises on the tailnet (for example both sites use `192.168.1.0/24`), STOP and tell the human. Two sites can't usefully share a subnet.

Record the answers:
- `$CIDRS`: the subnets, comma-separated with no spaces
- `$NAME`: the hostname
- `$EXIT`: `yes` or `no`
- `$TAG`: the tag, or leave it empty

## Step 6: install (AGENT)

Download the pinned release. The script checks it against SHA-256 checksums stored in the script itself.

```bash
scripts/ucg-tailscale.sh fetch
```

- `FETCH_OK`: continue.
- Any error or `CHECKSUM_MISMATCH`: STOP. Don't install, and tell the human that the upstream files don't match the pinned versions.

If the human wants to read the code first, the unpacked package is in `.cache/<tag>/review/`.

```bash
scripts/ucg-tailscale.sh install $IP
```

This copies the verified package to the UCG, checks it again there, and runs the pinned installer against that local copy. Nothing is downloaded from GitHub on the gateway itself. Expect it to take 1–3 minutes and to end with `Tailscaled started successfully`.

A notice about **slow TCP throughput on Cloud Gateway devices** is normal. Act on it only if the problem actually shows up in Step 10.

## Step 7: verify (AGENT)

```bash
scripts/ucg-tailscale.sh verify $IP
```

You need to see all of these: `MODE_TUN`, `TAILSCALE0_OK`, `FORWARD_OK`, `service: active` and `FIRMWARE_PERSIST_OK`. `LOGGED_OUT` is expected at this point.

- `MODE_USERSPACE` or `TAILSCALE0_MISSING`: STOP and report. Subnet routing can't work in that state, and it fails without any error message.

## Step 8: join the tailnet (AGENT runs, HUMAN signs in)

```bash
scripts/ucg-tailscale.sh up $IP $CIDRS $NAME $EXIT $TAG
```

Leave off `$TAG` if you're not using one. The command prints `To authenticate, visit:` and a URL, then **waits**. Give the URL to the human.

**HUMAN 8a:** open the URL, sign in to the correct tailnet, and click **Connect**.

The command ends with `Success.` If 15 minutes pass first, it times out; run it again to get a new URL.

These warnings are **expected**:
- `--snat-subnet-routes=false is set with --advertise-exit-node`. Confirm it's harmless with `nat-check` below.
- `Some peers are advertising routes but --accept-routes is false`. This is deliberate: the gateway shouldn't pull in routes from other sites.

```bash
scripts/ucg-tailscale.sh nat-check $IP
```

Expect `NAT_OK`. If you get `NAT_UNKNOWN`, carry on, but make sure the human tests the exit node in Step 9.

## Step 9: approve, then check (HUMAN, then AGENT)

Skip 9a and 9b if you used a tag and the policy file auto-approves it.

**HUMAN 9a:**
1. Go to <https://login.tailscale.com/admin/machines> and find `$NAME`.
2. Open its **⋯** menu and choose **Edit route settings…**.
3. Click **Approve all**. If `$EXIT=yes`, also tick **Use as exit node**.
4. Click **Save**.

**HUMAN 9b:** in the same **⋯** menu, choose **Disable key expiry**. If you skip this, the gateway drops off the tailnet when its key expires, after about 180 days.

Then check:

```bash
scripts/ucg-tailscale.sh routes $IP
```

- The `SELF $NAME active_routes=...` line should list every subnet in `$CIDRS`.
- An `OTHER_ROUTER` line that is **online** and lists the **same** subnet means another device is still routing it. Ask the human whether that device should stop. They can untick the route on that machine in the admin console, or run `tailscale set --advertise-routes=` on it. Then run `routes` again.

**HUMAN 9c: remote test.** On a phone using **mobile data**, with Tailscale turned on:
1. Open `https://<UCG LAN IP>`. The UniFi login page should load.
2. Open another service on the LAN.
3. If `$EXIT=yes`, choose **Exit node → $NAME**, then check that the phone's public IP is now the site's IP.

## Step 10: only if LAN traffic is very slow (AGENT, once the human agrees)

The symptom: ping works over Tailscale, but web pages and file copies crawl along at a few hundred kbps. This is a known issue on Cloud Gateways. The fix uses some extra CPU, so ask the human before applying it.

```bash
scripts/ucg-tailscale.sh tcp-fix $IP
```

Expect `TCP_FIX_APPLIED`. Then have the human repeat the test.

## Step 11: lock down SSH (HUMAN, then AGENT checks)

SSH was only needed for the install. Once the remote test in Step 9 passes, recommend turning it off. Tailscale keeps running without it, and it still survives reboots and firmware updates, because the gateway's own services handle that, not SSH.

**HUMAN 11a, recommended: turn SSH off.**
1. In the UniFi UI, go to **Settings → Control Plane → Console**.
2. Untick **SSH**.
3. Click **Apply Changes**.

**If the human wants to keep SSH on**, for example for regular maintenance:
- Replace the simple setup password with a long random one from a password manager.
- Use only the SSH key from Step 3 to log in.
- Never forward port 22 on the WAN.

Then check:

```bash
scripts/ucg-tailscale.sh ssh-port $IP
```

Expect `SSH_PORT_CLOSED` if SSH was turned off.

**Later maintenance** (`tcp-fix`, upgrades, uninstall) needs SSH again. Turn it back on (**HUMAN 2a**), run `key` to check access (repeat Step 3 if it says `KEY_MISSING`), do the work, and then turn SSH off again.

## Step 12: record what was done (AGENT)

Copy `docs/site-record-template.md` to `sites/<site>.md` and fill it in. The `sites/` folder is git-ignored, so the records stay private. **Never write any password or key into it.**

---

## Troubleshooting

### SSH login fails with `Permission denied`

Run this **once**:

```bash
scripts/ucg-tailscale.sh prompt $IP
```

| Result | Meaning | What to do |
|---|---|---|
| `PROMPT` | The UCG offers a password prompt, so the password is wrong or wasn't saved. | The human sets it again (HUMAN 2a), checking it with the eye icon in the dialog, then retries `ssh-copy-id` **once**, typing the password by hand. |
| `NO_PROMPT_LOCKED` | Too many failed attempts: root is temporarily locked out. | Wait **5 minutes** without trying to log in, then run `prompt` again. If it's still locked after 15 minutes, the human can restart the UCG from Control Plane → Console → Controls → **Restart**. The network drops for about 3 minutes. |
| `UNREACHABLE` | SSH can't be reached at all. | Go back to Step 2. |

The username is always `root`.

### Other problems

- **`REMOTE HOST IDENTIFICATION HAS CHANGED`**: this happens after a factory reset, or when a different device now has that IP. Tell the human. Only if they're sure it's the right device, they run `ssh-keygen -R $IP`.
- **`KEY_MISSING` after a firmware update**: firmware updates can wipe the SSH key. Tailscale itself survives updates. Repeat Step 3.
- **Errors from `apt` during install**: the UCG has no internet access or no working DNS. Report the output and STOP.
