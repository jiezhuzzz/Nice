#!/usr/bin/env bash
set -euo pipefail

CHI="$(cd "$(dirname "$0")" && pwd)/chi.sh"

LEASE_NAME="${1:?Usage: $0 <lease-name>}"
CHI_SITE="${CHI_SITE:-uc}"

case "$CHI_SITE" in
uc | tacc) ;;
*)
  echo "Unknown site: $CHI_SITE" >&2
  exit 1
  ;;
esac

INSTANCE="$LEASE_NAME-1"
# NICE's modules/ssh/ssh.nix includes ~/.ssh/chameleon-*.
SSH_ALIAS_FILE="$HOME/.ssh/chameleon-$CHI_SITE"
echo "Target instance: $INSTANCE (CHI@${CHI_SITE^^})"

ports=$("$CHI" openstack port list --server "$INSTANCE" -f json)
ips=$("$CHI" openstack floating ip list -f json)
last_ip=$(awk '$1 == "HostName" { print $2 }' "$SSH_ALIAS_FILE" 2>/dev/null || true)

attached_ip=$(jq -nr --argjson ports "$ports" --argjson ips "$ips" \
  'first($ips[] | select(.Port | IN($ports[].ID)) | ."Floating IP Address")')

if [ -n "$attached_ip" ]; then
  FLOATING_IP=$attached_ip
  echo "$FLOATING_IP is already attached"
elif jq -e --arg ip "$last_ip" 'any(.[]; ."Floating IP Address" == $ip and .Port == null)' <<<"$ips" >/dev/null; then
  FLOATING_IP=$last_ip
  echo "Reusing idle floating IP $FLOATING_IP"
else
  FLOATING_IP=$("$CHI" openstack floating ip create public -f value -c floating_ip_address)
  echo "Allocated floating IP $FLOATING_IP"
fi

# Recorded before attaching, so a failed attach reuses this IP on the next run
# instead of leaking it.
printf 'Host %s\n  HostName %s\n' "$CHI_SITE" "$FLOATING_IP" >"$SSH_ALIAS_FILE"

if [ -z "$attached_ip" ]; then
  echo "Attaching $FLOATING_IP to $INSTANCE..."
  "$CHI" openstack server add floating ip "$INSTANCE" "$FLOATING_IP"
fi

echo ""
echo "Verifying..."
"$CHI" openstack server show "$INSTANCE" -f json | jq '{name, status, addresses}'

echo ""
echo "SSH access:"
echo "  Bastion: ssh $CHI_SITE (or ssh cc@$FLOATING_IP)"
echo "  Other nodes: ssh -J cc@$FLOATING_IP cc@<private-ip>"
echo "Done."
