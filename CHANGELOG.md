# Changelog

All notable changes to `dgcosenza/dosbox-staging` are recorded automatically on each verified daily release.

Maintained by **Daniel G. Cosenza from FNX Labs**.

<!-- changelog:auto -->

## [0.83.1] — 2026-12-13

### Automated Daily Build
- Verified components: DOSBox Staging `0.83.1`, Base OS `Debian 13.8 (trixie-slim)`.
- Architectures verified: `linux/amd64, linux/arm64` (native smoke tests + Dive efficiency gate).
- Upstream status: no new upstream release since previous build; refreshed base OS and dependencies.
- Vulnerability gate: **0 fixable findings of any severity** in Trivy and Grype (SBOM scan) (47 upstream-unfixed).
- Published multi-arch digest (Docker Hub + GHCR + GitLab): `dgcosenza/dosbox-staging@sha256:b3d3a48d0163b0622421373d844f93020543d23acc7e729a5e4f3d5c048310e3` (Cosign OIDC signed + SPDX/CycloneDX SBOM + SLSA L3 provenance).
---
