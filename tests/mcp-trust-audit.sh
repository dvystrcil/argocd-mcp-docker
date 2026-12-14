#!/usr/bin/env bash
# Run homelab's MCP trust audit against this server's tool descriptions.
#
# The cluster's daily mcp-trust-audit Job cannot reach this server: the deploy
# repo's NetworkPolicy admits TCP 8080 only from namespace tinywebui-fork
# (dvystrcil/argocd-mcp#17), because the server runs with
# --allow-unauthenticated and the network is the only control on who calls its
# tools. So the build runs the audit here, before every release, and homelab's
# SKIPPED table points at this script.
#
# Usage: tests/mcp-trust-audit.sh <image> <path to homelab's bin/mcp-trust-audit.py>
#
# It audits the image the build just pushed, run by docker (dind on the ARC
# runner): the image is what ships.
#
# The server starts with a dummy ArgoCD URL and token. Listing tools calls no
# ArgoCD API, but without a token upstream answers every MCP request with
# HTTP 400. It is reached on this host's own non-loopback address through the
# published port, the same way as dvystrcil/tinyworkbench-mcp-docker.
set -euo pipefail

image=${1:?usage: $0 <image> <path to mcp-trust-audit.py>}
audit=${2:?usage: $0 <image> <path to mcp-trust-audit.py>}
[ -f "$audit" ] || { echo "no audit script at $audit" >&2; exit 2; }

name="mcp-trust-audit-$$"
cleanup() { docker rm -f "$name" >/dev/null 2>&1 || true; }
trap cleanup EXIT

ip=$(hostname -I 2>/dev/null | awk '{print $1}')
[ -n "$ip" ] || { echo "no non-loopback address on this host" >&2; exit 2; }
port=18080

docker run -d --name "$name" -p "$port:8080" \
  -e ARGOCD_BASE_URL=https://argocd.invalid \
  -e ARGOCD_API_TOKEN=audit-only \
  "$image" >/dev/null

up=""
for _ in $(seq 1 50); do
  if curl -sf -o /dev/null "http://$ip:$port/healthz"; then up=1; break; fi
  [ "$(docker inspect -f '{{.State.Running}}' "$name")" = true ] \
    || { echo "server exited:" >&2; docker logs "$name" >&2; exit 1; }
  sleep 0.2
done
[ -n "$up" ] || { echo "server not reachable at $ip:$port:" >&2; docker logs "$name" >&2; exit 1; }

# Exit status is the audit's: non-zero on any finding or if it could not
# audit the server at all.
python3 "$audit" --url argocd-mcp "http://$ip:$port"
