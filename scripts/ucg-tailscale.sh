#!/usr/bin/env bash
# shellcheck disable=SC2029  # remote command strings use only validated values
# ucg-tailscale.sh: install Tailscale on a UniFi Cloud Gateway (UCG) as a subnet
# router and exit node, using a pinned, checksum-verified release of
# SierraSoftworks/tailscale-unifi. Run it from a macOS or Linux workstation on
# the UCG's LAN.
#
# Each subcommand does one thing and prints a short CAPITALISED result word that
# a person or an AI agent can branch on. docs/agent-guide.md gives the order.
#
#   gateway                     print this workstation's default gateway IP
#   ssh-port   <ip>             SSH_PORT_OPEN | SSH_PORT_CLOSED
#   prompt     <ip>             PROMPT | NO_PROMPT_LOCKED | UNREACHABLE (sends no password)
#   key        <ip>             KEY_OK | KEY_MISSING
#   preflight  <ip>             firmware, model, TUN, forwarding, disk, existing install
#   networks   <ip>             LAN subnets on the UCG's bridge interfaces
#   fetch      [dir]            download the pinned installer + package, verify checksums
#   install    <ip> [dir]       install from the verified local files (nothing fetched from GitHub on the UCG)
#   verify     <ip>             TUN mode, tailscale0, forwarding, service, login state
#   up         <ip> <cidrs> <hostname> <yes|no> [tag:name]
#                               join the tailnet (prints a login URL, waits up to 15 min)
#   routes     <ip>             which tailnet node is the active router for each subnet
#   nat-check  <ip>             confirm UniFi masquerades tailnet traffic out the WAN
#   tcp-fix    <ip>             apply TS_TUN_DISABLE_TCP_GRO=1 (only if slow TCP is confirmed)
#   pins                        show the pinned upstream release and checksums
#
# The script never handles passwords, auth keys or login codes.

set -euo pipefail

# --- Pinned upstream release (see docs/maintaining.md to update) -------------
UPSTREAM_REPO="SierraSoftworks/tailscale-unifi"
UPSTREAM_TAG="v3.3.11"
UPSTREAM_COMMIT="b95f274459639ddb842db98d93a6ffcffca9faab"
INSTALL_SHA256="8333c25b07577c2a8cd8185ef783e38b9a90a2f7749bc68af151ce4ec9ef25a5"
PACKAGE_SHA256="87902943a800ac84090a8b068b0fc8a093e0389ef59e798e2970bb3ebd9efb8f"
# ------------------------------------------------------------------------------

INSTALL_URL="https://raw.githubusercontent.com/${UPSTREAM_REPO}/${UPSTREAM_COMMIT}/install.sh"
PACKAGE_URL="https://github.com/${UPSTREAM_REPO}/releases/download/${UPSTREAM_TAG}/tailscale-unifi.tgz"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_CACHE="${SCRIPT_DIR}/../.cache/${UPSTREAM_TAG}"
REMOTE_PKG="/tmp/tailscale-unifi.tgz"
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new)

die() { echo "ERROR: $*" >&2; exit 1; }

# Validate every value that ends up inside a remote command line.
need_host() {
  [[ -n "${1:-}" ]] || die "missing <ip> argument"
  [[ "$1" =~ ^[A-Za-z0-9.-]+$ ]] || die "invalid host: $1"
}
check_cidrs()    { [[ "$1" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/[0-9]{1,2}(,([0-9]{1,3}\.){3}[0-9]{1,3}/[0-9]{1,2})*$ ]] || die "invalid subnet list (want a.b.c.d/nn,a.b.c.d/nn): $1"; }
check_hostname() { [[ "$1" =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]] || die "invalid hostname (lowercase letters, digits, dashes): $1"; }
check_tag()      { [[ "$1" =~ ^tag:[a-z0-9-]+$ ]] || die "invalid tag (want tag:name): $1"; }

r() { local h="$1"; shift; ssh "${SSH_OPTS[@]}" "root@${h}" "$@"; }

sha256_of() {
  if command -v sha256sum >/dev/null; then sha256sum "$1" | awk '{print $1}'
  else shasum -a 256 "$1" | awk '{print $1}'; fi
}

verify_local() {
  local dir="$1" ok=0
  [[ -f "$dir/install.sh" && -f "$dir/tailscale-unifi.tgz" ]] || { echo "FILES_MISSING (run: $0 fetch)"; return 1; }
  [[ "$(sha256_of "$dir/install.sh")" == "$INSTALL_SHA256" ]] || { echo "CHECKSUM_MISMATCH install.sh"; ok=1; }
  [[ "$(sha256_of "$dir/tailscale-unifi.tgz")" == "$PACKAGE_SHA256" ]] || { echo "CHECKSUM_MISMATCH tailscale-unifi.tgz"; ok=1; }
  return $ok
}

cmd="${1:-}"; shift || true

case "$cmd" in
  gateway)
    if command -v route >/dev/null && route -n get default >/dev/null 2>&1; then
      route -n get default | awk '/gateway:/{print $2}'
    else
      ip route show default | awk '{print $3; exit}'
    fi
    ;;

  ssh-port)
    need_host "${1:-}"
    out="$(ssh -o BatchMode=yes -o ConnectTimeout=5 -o PreferredAuthentications=none \
             -o StrictHostKeyChecking=accept-new "root@$1" true 2>&1 || true)"
    if grep -qiE 'permission denied|authenticat' <<<"$out"; then
      echo "SSH_PORT_OPEN"
    else
      echo "SSH_PORT_CLOSED  (turn on SSH: UniFi Settings > Control Plane > Console > SSH)"
    fi
    ;;

  prompt)
    # Requests keyboard-interactive auth and reports whether a password prompt is
    # offered. No password is sent, but an unanswered prompt may count as one
    # failed login, so run this sparingly.
    need_host "${1:-}"
    out="$(ssh -vv -o ConnectTimeout=5 -o PreferredAuthentications=keyboard-interactive \
            -o NumberOfPasswordPrompts=1 -o StrictHostKeyChecking=accept-new \
            "root@$1" true </dev/null 2>&1 || true)"
    if grep -q 'num_prompts 1' <<<"$out"; then
      echo "PROMPT  (password login is available)"
    elif grep -qi 'Permission denied' <<<"$out"; then
      echo "NO_PROMPT_LOCKED  (probably locked out after failed logins: wait 5 min, do not retry sooner)"
    else
      echo "UNREACHABLE"
    fi
    ;;

  key)
    need_host "${1:-}"
    if r "$1" true 2>/dev/null; then echo "KEY_OK"; else echo "KEY_MISSING"; fi
    ;;

  preflight)
    need_host "${1:-}"
    # shellcheck disable=SC2016  # expanded on the UCG, not locally
    r "$1" '
      fw=$(/usr/bin/ubnt-device-info firmware_detail 2>/dev/null || echo unknown)
      echo "firmware: $fw"
      echo "model: $(/usr/bin/ubnt-device-info model 2>/dev/null || echo unknown)"
      major=${fw%%.*}
      case "$major" in (*[!0-9]*|"") echo "FIRMWARE_UNKNOWN";; (*) if [ "$major" -ge 2 ]; then echo "FIRMWARE_OK"; else echo "FIRMWARE_TOO_OLD (need UniFi OS 2.x or later)"; fi;; esac
      if [ -c /dev/net/tun ]; then echo "TUN_OK"; else echo "TUN_MISSING (userspace mode only: subnet routing will not work)"; fi
      echo "ip_forward: $(sysctl -n net.ipv4.ip_forward)"
      echo "data_free: $(df -h /data | awk "NR==2{print \$4}")"
      if [ -d /data/tailscale ]; then echo "EXISTING_INSTALL /data/tailscale"; else echo "NO_EXISTING_INSTALL"; fi
      for t in curl jq sha256sum systemctl; do command -v $t >/dev/null || echo "MISSING_TOOL $t"; done
      if command -v tailscale >/dev/null; then echo "tailscale: $(tailscale version | head -1)"; fi
    '
    ;;

  networks)
    need_host "${1:-}"
    # Address/prefix per bridge, converted to the network address locally.
    # shellcheck disable=SC2016
    r "$1" 'ip -4 -o addr show' | awk '
      $2 ~ /^br/ {
        split($4, a, "/"); split(a[1], o, "."); p = a[2] + 0
        ip = ((o[1]*256 + o[2])*256 + o[3])*256 + o[4]
        size = 2^(32 - p); net = int(ip / size) * size
        printf "%s %d.%d.%d.%d/%d (gateway %s)\n", $2,
          int(net/16777216)%256, int(net/65536)%256, int(net/256)%256, net%256, p, a[1]
      }'
    ;;

  fetch)
    dir="${1:-$DEFAULT_CACHE}"; mkdir -p "$dir"
    curl -fsSL "$INSTALL_URL" -o "$dir/install.sh"
    curl -fsSL "$PACKAGE_URL" -o "$dir/tailscale-unifi.tgz"
    if verify_local "$dir"; then
      rm -rf "$dir/review"; mkdir -p "$dir/review"; tar xzf "$dir/tailscale-unifi.tgz" -C "$dir/review"
      echo "FETCH_OK ${UPSTREAM_REPO} ${UPSTREAM_TAG}"
      echo "files:  $dir/install.sh  $dir/tailscale-unifi.tgz"
      echo "review: $dir/review/ (unpacked package, for reading)"
    else
      rm -f "$dir/install.sh" "$dir/tailscale-unifi.tgz"
      die "downloaded files do not match the pinned checksums; deleted them. Do not install."
    fi
    ;;

  install)
    need_host "${1:-}"; dir="${2:-$DEFAULT_CACHE}"
    verify_local "$dir" >/dev/null || die "local files missing or checksums wrong; run: $0 fetch"
    # 1. Copy the verified package to the UCG and check it again there.
    ssh "${SSH_OPTS[@]}" "root@$1" "cat > ${REMOTE_PKG}" <"$dir/tailscale-unifi.tgz"
    r "$1" "echo '${PACKAGE_SHA256}  ${REMOTE_PKG}' | sha256sum -c - >/dev/null" \
      || die "package checksum failed on the UCG"
    # 2. Point the verified installer at the local package instead of GitHub.
    patched="$(sed -E "s#^([[:space:]]*)PACKAGE_URL=.*#\1PACKAGE_URL=\"file://${REMOTE_PKG}\"#" "$dir/install.sh")"
    [[ "$(grep -c "file://${REMOTE_PKG}" <<<"$patched")" == 2 ]] || die "installer layout changed; update docs/maintaining.md pins"
    # 3. Run it, then tidy up.
    ssh "${SSH_OPTS[@]}" "root@$1" 'sh -s' <<<"$patched" 2>&1 | grep -vE '^debconf:|Reading database' || true
    r "$1" "rm -f ${REMOTE_PKG}"
    ;;

  verify)
    need_host "${1:-}"
    # shellcheck disable=SC2016
    r "$1" '
      flags=$(sed -n "s/^TAILSCALED_FLAGS=//p" /data/tailscale/tailscale-env 2>/dev/null | tr -d "\"")
      case "$flags" in (*userspace-networking*) echo "MODE_USERSPACE (BAD: subnet routing will not work)";; (*) echo "MODE_TUN";; esac
      if ip link show tailscale0 >/dev/null 2>&1; then echo "TAILSCALE0_OK"; else echo "TAILSCALE0_MISSING"; fi
      if [ "$(sysctl -n net.ipv4.ip_forward)" = 1 ]; then echo "FORWARD_OK"; else echo "FORWARD_OFF"; fi
      echo "service: $(systemctl is-active tailscaled)"
      if systemctl is-enabled tailscale-install.timer >/dev/null 2>&1; then echo "FIRMWARE_PERSIST_OK"; else echo "FIRMWARE_PERSIST_MISSING"; fi
      st=$(tailscale status --self=true --peers=false 2>&1 | head -1)
      case "$st" in (*"Logged out"*) echo "LOGGED_OUT";; (100.*) echo "LOGGED_IN $st";; (*) echo "STATUS $st";; esac
    '
    ;;

  up)
    need_host "${1:-}"
    cidrs="${2:?subnets, e.g. 192.168.1.0/24,192.168.20.0/24}"; check_cidrs "$cidrs"
    name="${3:?hostname, e.g. ucg-site2}"; check_hostname "$name"
    exitn="${4:?exit node: yes or no}"; [[ "$exitn" == yes || "$exitn" == no ]] || die "exit node must be yes or no"
    extra=""
    [[ "$exitn" == yes ]] && extra+=" --advertise-exit-node"
    if [[ -n "${5:-}" ]]; then check_tag "$5"; extra+=" --advertise-tags=$5"; fi
    echo "Watch for 'To authenticate, visit:' and give that URL to the human."
    r "$1" "tailscale up --advertise-routes=${cidrs}${extra} --snat-subnet-routes=false --accept-routes=false --hostname=${name} --timeout=15m"
    ;;

  routes)
    need_host "${1:-}"
    # shellcheck disable=SC2016
    r "$1" 'tailscale status --json | jq -r '\''
      "SELF \(.Self.HostName) active_routes=\(.Self.PrimaryRoutes // [] | join(","))",
      (.Peer[] | select((.PrimaryRoutes // []) | length > 0)
        | "OTHER_ROUTER \(.HostName) \(if .Online then "online" else "offline" end) \(.PrimaryRoutes | join(","))")
    '\'''
    ;;

  nat-check)
    need_host "${1:-}"
    if r "$1" 'iptables -t nat -S 2>/dev/null | grep -qE "UBIOS_POSTROUTING_USER_HOOK.*(MASQUERADE|SNAT|! --match-set UBIOS_ALL_ADDRv4)"'; then
      echo "NAT_OK  (UniFi's WAN masquerade covers tailnet sources, so the exit node works with --snat-subnet-routes=false)"
    else
      echo "NAT_UNKNOWN  (UniFi WAN masquerade rule not found: test the exit node from a phone)"
    fi
    ;;

  tcp-fix)
    need_host "${1:-}"
    r "$1" 'grep -q "^TS_TUN_DISABLE_TCP_GRO=1" /data/tailscale/tailscale-env || echo "TS_TUN_DISABLE_TCP_GRO=1" >> /data/tailscale/tailscale-env; /data/tailscale/manage.sh install! >/dev/null && echo TCP_FIX_APPLIED'
    ;;

  pins)
    printf 'repo     %s\ntag      %s\ncommit   %s\ninstall  %s\npackage  %s\n' \
      "$UPSTREAM_REPO" "$UPSTREAM_TAG" "$UPSTREAM_COMMIT" "$INSTALL_SHA256" "$PACKAGE_SHA256"
    ;;

  ""|-h|--help|help)
    awk 'NR > 2 && /^#/ { sub(/^# ?/, ""); print; next } NR > 2 { exit }' "$0"
    ;;

  *) die "unknown subcommand: $cmd (try: $0 help)" ;;
esac
