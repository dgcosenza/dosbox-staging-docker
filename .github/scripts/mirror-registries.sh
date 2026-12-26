#!/usr/bin/env bash
# Mirror identical OCI digests and keyless Cosign signatures from GHCR to
# GitLab Container Registry when GITLAB_USERNAME and GITLAB_TOKEN are
# configured as repository secrets.
#
# Stages by immutable commit tag first, signs and verifies Cosign OIDC
# signatures, and only then promotes public moving tags (e.g. latest).
#
# Maintainer: Daniel G. Cosenza from FNX Labs
#
# Usage:
#   mirror-registries.sh --spec "<slug>|<digest>|<tag1,tag2>" [--spec '<next>']
#
# Optional environment variables (skip registry cleanly when unset):
#   GITLAB_USERNAME, GITLAB_TOKEN, GITLAB_NAMESPACE (default: dgcosenza/containers)
set -euo pipefail

SOURCE_OWNER="${SOURCE_OWNER:-dgcosenza}"
SPECS=()

while [ "$#" -gt 0 ]; do
  case "$1" in
    --spec)
      SPECS+=("$2")
      shift 2
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

if [ "${#SPECS[@]}" -eq 0 ]; then
  echo "ERROR: at least one --spec '<slug>|<digest>|<tags>' is required." >&2
  exit 2
fi

retry_backoff() {
  local label="$1"
  shift
  local _a _delay
  for _a in 1 2 3 4; do
    if "$@"; then
      return 0
    fi
    case "$_a" in
      1) _delay=10 ;;
      2) _delay=25 ;;
      3) _delay=60 ;;
      *) return 1 ;;
    esac
    echo "${label} attempt ${_a} failed; retrying in ${_delay}s" >&2
    sleep "$_delay"
  done
  return 1
}

cosign_retry() {
  retry_backoff "cosign" "$@"
}

registry_retry() {
  retry_backoff "registry" "$@"
}

gitlab_login_retry() {
  local _a _delay
  for _a in 1 2 3 4; do
    if printf '%s' "${GITLAB_TOKEN}" | crane auth login registry.gitlab.com -u "${GITLAB_USERNAME}" --password-stdin; then
      return 0
    fi
    case "$_a" in
      1) _delay=10 ;;
      2) _delay=25 ;;
      3) _delay=60 ;;
      *) return 1 ;;
    esac
    echo "GitLab registry login attempt ${_a} failed; retrying in ${_delay}s" >&2
    sleep "$_delay"
  done
  return 1
}

mirror_to_registry() {
  local label="$1"
  local target_prefix="$2"

  for spec in "${SPECS[@]}"; do
    IFS='|' read -r slug digest tags_csv <<< "$spec"
    if [ -z "$slug" ] || [ -z "$digest" ] || [ -z "$tags_csv" ]; then
      echo "ERROR: invalid spec: ${spec}" >&2
      exit 2
    fi

    local src_ref="ghcr.io/${SOURCE_OWNER}/${slug}@${digest}"
    local dst_repo="${target_prefix}/${slug}"

    IFS=',' read -r -a tag_arr <<< "$tags_csv"
    local stage_tag=""
    local t
    for t in "${tag_arr[@]}"; do
      case "$t" in
        sha-*|*-sha-*) stage_tag="$t"; break ;;
      esac
    done
    if [ -z "$stage_tag" ]; then
      stage_tag="${tag_arr[${#tag_arr[@]}-1]}"
    fi

    echo "==> [${label}] Staging ${src_ref} -> ${dst_repo}:${stage_tag}"
    registry_retry crane copy "${src_ref}" "${dst_repo}:${stage_tag}"

    local mirrored_digest
    mirrored_digest="$(registry_retry crane digest "${dst_repo}:${stage_tag}")"
    if [ "${mirrored_digest}" != "${digest}" ]; then
      echo "ERROR: [${label}] digest mismatch for ${dst_repo}: expected ${digest}, got ${mirrored_digest}" >&2
      exit 1
    fi
    echo "==> [${label}] Verified identical digest: ${dst_repo}@${mirrored_digest}"

    if command -v cosign >/dev/null 2>&1; then
      echo "==> [${label}] Signing ${dst_repo}@${digest} with Cosign OIDC"
      cosign_retry cosign sign --yes "${dst_repo}@${digest}"
      local plat_digests
      plat_digests="$(registry_retry crane manifest "${src_ref}" | jq -r '.manifests[]? | select((.platform.os // "") != "" and (.platform.os // "") != "unknown") | .digest' || true)"
      local pd
      for pd in $plat_digests; do
        [ -n "$pd" ] && cosign_retry cosign sign --yes "${dst_repo}@${pd}"
      done
      if [ -n "${GITHUB_REPOSITORY:-}" ]; then
        echo "==> [${label}] Verifying Cosign OIDC signature before tag promotion"
        cosign_retry cosign verify \
          --certificate-identity-regexp="^https://github\.com/${GITHUB_REPOSITORY}/\.github/workflows/daily\.yml@refs/heads/main$" \
          --certificate-oidc-issuer="https://token.actions.githubusercontent.com" \
          "${dst_repo}@${digest}" >/dev/null
      fi
    fi

    echo "==> [${label}] Promoting verified tags on ${dst_repo}@${digest}"
    for t in "${tag_arr[@]}"; do
      if [ -n "$t" ] && [ "$t" != "$stage_tag" ]; then
        registry_retry crane tag "${dst_repo}@${digest}" "$t"
      fi
    done
  done
}

if [ -n "${GITLAB_USERNAME:-}" ] && [ -n "${GITLAB_TOKEN:-}" ]; then
  GITLAB_NS="${GITLAB_NAMESPACE:-${SOURCE_OWNER}/containers}"
  gitlab_login_retry
  mirror_to_registry "GitLab" "registry.gitlab.com/${GITLAB_NS}"
else
  echo "Skipping GitLab mirror (GITLAB_USERNAME/GITLAB_TOKEN not configured)."
fi
