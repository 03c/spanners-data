#!/usr/bin/env bash
# Builds the release body from the checked-out tree and the downloaded assets.
# It runs in the publish job, after download-artifact, so every size below is
# measured from the file that is actually attached rather than guessed.
set -euo pipefail

version=${RELEASE_VERSION:?RELEASE_VERSION is not set}
tag=${RELEASE_TAG:?RELEASE_TAG is not set}
is_tag=${IS_TAG:-false}
dist=${PACKAGE_DIR:-dist}
out=${OUT:-notes.md}

commit=$(git rev-parse --short HEAD)
built=$(date -u +%Y-%m-%d)

# The previous stable tag is the changelog boundary. On a tag build the new tag
# is checked out, so start at its parent; on main the latest reachable tag is
# the last stable release. No tag yet means "since the beginning".
previous=""
if [ "$is_tag" = "true" ]; then
  previous=$(git describe --tags --abbrev=0 --match 'v*' "${tag}^" 2>/dev/null || true)
else
  previous=$(git describe --tags --abbrev=0 --match 'v*' HEAD 2>/dev/null || true)
fi
if [ -n "$previous" ]; then
  range="${previous}..HEAD"
else
  range="HEAD"
fi
# Merge commits add no information for someone reading a changelog. The cap
# keeps a long stretch between releases readable. `-n 50` is git's own limit:
# piping into head would trip pipefail when git is killed by SIGPIPE.
changes=$(git log --no-merges -n 50 --pretty=format:'- %s (%h)' "$range")

{
  echo "spanners **${version}** — commit \`${commit}\`, built ${built}."
  echo
  if [ "$is_tag" != "true" ]; then
    echo "This is a rolling development build. Stable releases are tagged \`vX.Y.Z\`."
    echo
  fi

  echo "## What's changed"
  echo
  if [ -n "$changes" ]; then
    if [ -n "$previous" ]; then
      echo "Since \`${previous}\`:"
      echo
    fi
    printf '%s\n' "$changes"
  else
    echo "No user-facing changes since the last release."
  fi
  echo

  echo "## Downloads"
  echo
  echo "| Platform | File | Size |"
  echo "| --- | --- | --- |"
  for f in "$dist"/*; do
    case "$f" in *.sha256) continue ;; esac
    [ -f "$f" ] || continue
    name=$(basename "$f")
    case "$name" in
      *linux-x64*) platform="Linux x64" ;;
      *windows-x64*) platform="Windows x64" ;;
      *) platform="Other" ;;
    esac
    printf '| %s | `%s` | %s |\n' "$platform" "$name" "$(du -h "$f" | cut -f1)"
  done
  echo

  echo "## Install"
  echo
  echo "Linux:"
  echo
  echo '```bash'
  echo "chmod +x spanners-${version}-linux-x64"
  echo "./spanners-${version}-linux-x64 --version"
  echo '```'
  echo
  echo "Windows:"
  echo
  echo '```powershell'
  echo ".\spanners-${version}-windows-x64.exe --version"
  echo '```'
  echo
  echo "The archives contain the same binary; unpack them if you prefer."
  echo

  echo "## Checksums"
  echo
  echo "| File | SHA-256 |"
  echo "| --- | --- |"
  for f in "$dist"/*.sha256; do
    [ -f "$f" ] || continue
    echo "| \`$(basename "${f%.sha256}")\` | \`$(cut -d' ' -f1 "$f")\` |"
  done
} > "$out"

cat "$out"
