# argocd-mcp-docker

Harbor-published wrapper image around [`argoproj-labs/mcp-for-argocd`](https://github.com/argoproj-labs/mcp-for-argocd) (npm package `argocd-mcp`), pinned to v0.9.0 and started in streamable-HTTP mode (`argocd-mcp http --port 8080`) so it's reachable as an OWUI MCP tool server.

Deploy manifests live in the sibling repo [`dvystrcil/argocd-mcp`](https://github.com/dvystrcil/argocd-mcp) (three-repo split — see `architecture/owui-extensibility-mechanisms.md` in `dvystrcil/homelab`).

## Auth

The upstream server itself does no read/write scoping — whatever `ARGOCD_API_TOKEN` can do, the tool can do. This homelab wires it up with a **read-only ArgoCD RBAC role** (`applications`/`logs` get+list only, no `sync`/`create`/`update`/`delete`/`action`). See `dvystrcil/homelab#815` for the RBAC policy and live verification receipt.

## Endpoints (upstream, v0.9.0)

- `GET /healthz` — health check
- `GET|POST /mcp` — MCP streamable-HTTP endpoint. Needs `Authorization: Bearer <MCP_AUTH_TOKEN>` only if `MCP_AUTH_TOKEN` is set.

## Inbound auth (v0.9.0+)

Upstream v0.9.0 (GHSA-rp45-5x3v-48mr) binds `127.0.0.1` by default. This image
sets `MCP_BIND_ADDRESS=0.0.0.0` so the Service and kubelet probes can reach the
pod. On a non-loopback bind, upstream refuses to start unless `MCP_AUTH_TOKEN`
is set or `--allow-unauthenticated` is passed. The `ENTRYPOINT` passes
`--allow-unauthenticated`, so the image starts without a token. Who can call it
is decided by the network instead: the deploy repo's NetworkPolicy admits
TCP 8080 only from namespace `tinywebui-fork`
([dvystrcil/argocd-mcp#17](https://github.com/dvystrcil/argocd-mcp/pull/17)).
Do not run this image where its port is reachable by untrusted clients.
If `MCP_AUTH_TOKEN` is set, upstream still requires the bearer.
`/healthz` is always unauthenticated.

## Build

```bash
docker build -t argocd-mcp .
docker run -p 127.0.0.1:8080:8080 -e ARGOCD_BASE_URL=<url> -e ARGOCD_API_TOKEN=<token> argocd-mcp
```

## License

[MIT](LICENSE) — see LICENSE. This repo only wraps upstream's published npm package; it carries none of upstream's own code.
