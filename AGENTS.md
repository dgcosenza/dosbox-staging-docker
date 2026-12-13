# Repository Guidelines

Maintained by **Daniel G. Cosenza from FNX Labs**.

## Scope & Architecture
- Single-purpose, hardened OCI container image (`dgcosenza/dosbox-staging`) published with identical multi-arch digests (`linux/amd64`, `linux/arm64`) to Docker Hub, GHCR, and GitLab Container Registry.
- Runtime prioritizes minimal Debian `trixie-slim` packages, non-root execution (`abc`, UID/GID `1000`), `tini` as PID 1, loopback-only VNC (`127.0.0.1:5900`), ECDSA P-384 TLS on NGINX (`:3001`), and end-to-end health verification (`/usr/local/bin/healthcheck.sh`).

## Non-Negotiable Security & Supply-Chain Rules
- **Zero fixable CVEs:** Both Trivy and Grype (on SPDX SBOM) must report `0` fixable findings of any severity before release. Never weaken or bypass gates.
- **Image efficiency:** Dive efficiency must remain `>= 95%` (use flattened `FROM scratch` final stage where appropriate).
- **Cryptographic provenance:** Verify pushed GHCR rootfs layers match the scanned local image; stage by commit tag, Cosign OIDC sign, attach SPDX/CycloneDX SBOMs + SLSA Build L3 provenance, and run `cosign verify` before promoting `:latest` or version tags.
- **Pinned tooling:** Pin all GitHub Actions to full 40-char commit SHAs and verify downloaded release binaries/archives with SHA-256 checksums.
- **No unauthenticated remote access:** Never expose raw unauthenticated VNC (`-localhost` must stay enabled on TigerVNC) or relax authentication defaults.

## Local Validation
Run before opening a PR or pushing changes:
```bash
.github/scripts/public-check.sh
hadolint --config .hadolint.yaml Dockerfile
shellcheck -S warning $(git ls-files '*.sh')
zizmor --offline .github/workflows
```

## Public Content & Attribution
- Preserve maintainer attribution (`Daniel G. Cosenza from FNX Labs`), dual MIT packaging / upstream SPDX license badges, and the `<!-- versions:start -->` / `<!-- versions:end -->` README markers.
- Never commit secrets, personal emails, private hostnames, or deployment-specific details; `.github/scripts/public-check.sh` is mandatory and blocking.
