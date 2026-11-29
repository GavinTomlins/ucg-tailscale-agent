# Updating to a new upstream release

The helper script pins one release of [SierraSoftworks/tailscale-unifi](https://github.com/SierraSoftworks/tailscale-unifi). You can see the current pins in two ways:
- run `scripts/ucg-tailscale.sh pins`
- read the "Pinned upstream release" block near the top of `scripts/ucg-tailscale.sh`

The pin covers only the wrapper package. Tailscale itself still updates daily from Tailscale's signed apt repository, unless `TAILSCALE_AUTOUPDATE="false"`. So only move the pin when you need an upstream fix, such as support for a new firmware version.

## Steps

1. **Find the new release and the commit it was built from.**

   ```bash
   curl -fsSL https://api.github.com/repos/SierraSoftworks/tailscale-unifi/releases/latest | jq -r '.tag_name, .target_commitish, (.assets[] | select(.name=="tailscale-unifi.tgz") | .digest)'
   ```

   `target_commitish` should be a full 40-character commit SHA. If it shows a branch name such as `main` instead, look up the commit that the tag points to.

2. **Download both files at those exact versions.** Use a fresh empty folder, then compute their SHA-256 hashes.

   ```bash
   mkdir -p /tmp/tsu-new && cd /tmp/tsu-new
   ```

   ```bash
   curl -fsSLO https://raw.githubusercontent.com/SierraSoftworks/tailscale-unifi/<COMMIT>/install.sh
   ```

   ```bash
   curl -fsSLO https://github.com/SierraSoftworks/tailscale-unifi/releases/download/<TAG>/tailscale-unifi.tgz
   ```

   ```bash
   shasum -a 256 install.sh tailscale-unifi.tgz
   ```

   The `.tgz` hash must match the `digest` from step 1. If it doesn't, stop and don't use this release.

3. **Review the changes before trusting them.**

   ```bash
   mkdir review && tar xzf tailscale-unifi.tgz -C review
   ```

   Compare against the previous release (`git diff <old-tag> <new-tag>` in a clone of upstream). Look in particular for:
   - new network destinations (today only `pkgs.tailscale.com`)
   - `eval`, `base64`, or anything that pipes into `sh`
   - new writes outside `/data/tailscale`, `/data/on_boot.d`, `/etc/apt`, `/etc/default/tailscaled` and `/etc/systemd/system`
   - changes to UniFi services, user accounts, SSH or firewall rules

4. **Check that the installer still has exactly two `PACKAGE_URL=` lines.**

   ```bash
   grep -c '^[[:space:]]*PACKAGE_URL=' install.sh
   ```

   This must print `2`. The `install` subcommand rewrites those two lines to point at the verified local package, and it refuses to run if the layout has changed.

5. **Update the five pin values** in `scripts/ucg-tailscale.sh`: `UPSTREAM_TAG`, `UPSTREAM_COMMIT`, `INSTALL_SHA256`, `PACKAGE_SHA256`, and `UPSTREAM_REPO` if the repository moves.

6. **Test the new pins.**
   - Run `scripts/ucg-tailscale.sh fetch` and expect `FETCH_OK`.
   - Install on a test gateway and run `verify`.
   - Add a row to the "Tested on" table in the README.
   - Commit the change, naming the old and new tags in the message.

Never change a checksum only to make `fetch` pass. A mismatch means the upstream files changed after they were pinned.
