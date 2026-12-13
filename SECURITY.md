# Security Policy

Maintainer: **Daniel G. Cosenza from FNX Labs**.

## Supported Versions

Only the latest daily build of `dgcosenza/dosbox-staging` built from official `dosbox-staging/dosbox-staging` sources/releases on Debian 13 (`trixie-slim`) is actively maintained and receives automated daily security rebuilds.

## Automated Vulnerability Scanning

Every build in GitHub Actions is scanned with **Trivy**, **Grype** (against the Syft SPDX SBOM), **Hadolint**, **Gitleaks**, and **Dive**:

- **Hard gate:** Builds fail and block publication if Trivy (`--ignore-unfixed`, severities `UNKNOWN,LOW,MEDIUM,HIGH,CRITICAL`) or Grype (`--only-fixed --fail-on negligible`) detects any **fixable vulnerability of any severity** in OS packages or application dependencies.
- **Daily rebuilds:** Scheduled daily builds run with `--no-cache`, apply `apt-get update && apt-get -y upgrade`, and resolve the latest official upstream release and base image digest.
- **Unfixed advisories:** Advisories without an upstream vendor fix are tracked in CI artifacts (`trivy-report`) and resolved automatically once Debian Security or upstream publishes fixes.

## Reporting a Vulnerability

- **Container packaging, scripts, or CI issues:** Open a private security advisory via GitHub Security Advisories at [`dgcosenza/dosbox-staging-staging-docker`](https://github.com/dgcosenza/dosbox-staging-staging-docker/security/advisories/new).
- **Upstream `DOSBox Staging` issues:** Report directly to upstream at [dosbox-staging/dosbox-staging](https://www.dosbox.com/).
