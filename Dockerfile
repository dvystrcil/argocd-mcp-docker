# Wraps argoproj-labs/mcp-for-argocd's published npm package (`argocd-mcp`)
# as a streamable-HTTP MCP server for OWUI. Upstream's CLI (v0.8.0+) exposes
# `argocd-mcp http --port <n>` with a `/healthz` route and the MCP endpoint
# at `/mcp` (confirmed by reading src/server/transport.ts and src/cmd/cmd.ts
# at that tag -- the abandoned first attempt at this image used the wrong
# subcommand, `http-stream`, which only existed in the 0.4.x line).
FROM node:26-alpine

# renovate: datasource=npm depName=argocd-mcp
ARG ARGOCD_MCP_VERSION=0.9.0

RUN mkdir -p /home/node/.npm-global \
    && chown -R node:node /home/node

USER node
ENV HOME=/home/node
ENV npm_config_prefix=/home/node/.npm-global
ENV PATH="/home/node/.npm-global/bin:${PATH}"

RUN npm install -g "argocd-mcp@${ARGOCD_MCP_VERSION}"

# v0.9.0 (GHSA-rp45-5x3v-48mr) binds 127.0.0.1 by default. In a pod that is
# unreachable from the Service and from kubelet probes, so bind every interface
# of the pod network namespace. Upstream refuses to start on a non-loopback
# bind unless MCP_AUTH_TOKEN is set or --allow-unauthenticated is passed.
#
# This image passes --allow-unauthenticated (upstream has no env equivalent).
# Callers are limited at the network instead: the deploy repo
# dvystrcil/argocd-mcp has a NetworkPolicy that admits TCP 8080 only from
# namespace tinywebui-fork (dvystrcil/argocd-mcp#17), the Service is ClusterIP
# only, and the ArgoCD token is read-only. If MCP_AUTH_TOKEN is set anyway,
# upstream still requires the bearer. /healthz is always unauthenticated.
ENV MCP_BIND_ADDRESS=0.0.0.0

# --stateless: no MCP sessions. Stateful, a pod restart forgets every session
# and upstream answers the old session ID with 400 (not the spec's 404), which
# clients don't treat as "reconnect": twui's argocd calls failed until a manual
# Reconnect (2026-12-14). Every tool is a plain request/response, so nothing
# needs a session.
EXPOSE 8080
ENTRYPOINT ["argocd-mcp", "http", "--port", "8080", "--allow-unauthenticated", "--stateless"]
