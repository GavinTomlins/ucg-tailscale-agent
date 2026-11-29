# Optional: auto-approve gateways with a tag

Normally every new gateway needs two clicks in the Tailscale admin console: **approve routes** and **disable key expiry**. Tagging the gateways removes both:

- **Routes and the exit node are approved automatically**, through `autoApprovers`.
- **Key expiry is turned off by default for tagged devices.**

## Policy file snippet

Add these sections to your tailnet policy file under **Access controls** in the admin console, or wherever you manage it as code. Change the subnets to match yours.

```jsonc
{
  "tagOwners": {
    // Members of the "admin" group may apply this tag when a gateway logs in.
    "tag:ucg": ["autogroup:admin"]
  },

  "autoApprovers": {
    "routes": {
      // Gateways tagged tag:ucg may advertise these subnets without manual approval.
      "192.168.1.0/24": ["tag:ucg"],
      "192.168.20.0/24": ["tag:ucg"]
    },
    "exitNode": ["tag:ucg"]
  }
}
```

Then pass the tag as the last argument in Step 8:

```bash
scripts/ucg-tailscale.sh up $IP 192.168.1.0/24 ucg-site2 yes tag:ucg
```

## Things to know before using tags

- **A tagged device belongs to the tag, not to a person.** If your policy file has its own access rules (not the default allow-all), make sure they still let your devices reach `tag:ucg` and the subnets behind it.
- **Only tag owners can apply the tag.** The person who completes the login in Step 8 must belong to a group listed under `tagOwners`.
- **Approval is limited to the listed subnets.** A gateway that advertises a subnet not listed under `autoApprovers` still needs manual approval for it.
- **Keep the policy file in version control** if you manage several sites, so that subnet approvals are reviewed like code.
