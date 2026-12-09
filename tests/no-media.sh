#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
found="$(git ls-files | grep -Ei '(^|/)(media|dist)/|\.(png|gif|jpe?g|webp|mp4|webm|mov|cast|ans)$' || true)"
if [ -n "$found" ]; then
  echo "media belongs in release assets, not the repository:" >&2
  echo "$found" >&2
  exit 1
fi
