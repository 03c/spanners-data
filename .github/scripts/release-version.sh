#!/usr/bin/env bash
# One place decides what this run releases, so the Linux leg, the Windows leg
# and the publish job cannot disagree about the version or the release tag.
#
# Writes GitHub Actions outputs when GITHUB_OUTPUT is set; otherwise prints
# them, which is how this is exercised locally.
set -euo pipefail

# The workspace version is the only version the manifest carries; members
# inherit it, so this line is the release source of truth for a tag.
workspace_version=$(sed -n '/^\[workspace.package\]/,/^\[/ s/^version = "\(.*\)"/\1/p' Cargo.toml | head -n 1)
if [ -z "$workspace_version" ]; then
  echo "::error::Cargo.toml has no version under [workspace.package]"
  exit 1
fi

is_tag=false
tag="main-build"

# A tag and a manual run of a tag both mean "stable release"; everything else
# (a merge to main, or a dispatch from a branch) rolls the main-build tag.
if [ "${GITHUB_EVENT_NAME:-}" = "push" ] || [ "${GITHUB_EVENT_NAME:-}" = "workflow_dispatch" ]; then
  if [[ "${GITHUB_REF:-}" == refs/tags/v* ]]; then
    is_tag=true
    tag="$GITHUB_REF_NAME"
    version="${GITHUB_REF_NAME#v}"
    if [ "$version" != "$workspace_version" ]; then
      echo "::error::tag $GITHUB_REF_NAME does not match [workspace.package] version $workspace_version in Cargo.toml; bump the manifest, commit it, and re-tag"
      exit 1
    fi
  fi
fi
if [ "$is_tag" = "false" ]; then
  version="${workspace_version}-dev.${GITHUB_RUN_NUMBER:?GITHUB_RUN_NUMBER is not set}"
fi

emit() {
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    echo "$1=$2" >> "$GITHUB_OUTPUT"
  else
    echo "$1=$2"
  fi
}

emit version "$version"
emit is_tag "$is_tag"
emit tag "$tag"
