#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

echo "=== Collective Repo Drift Check ==="
git status -sb || true

echo "--- Recent Commits ---"
git log -n 5 --oneline || true

echo "--- Upstream Sync ---"
if git rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1; then
  git rev-list --left-right --count '@{u}...HEAD' | awk '{print "Behind upstream: " $1 " | Ahead of upstream: " $2}'
else
  echo "No upstream tracking branch configured."
fi

echo "--- Tracked .so Artifacts ---"
git ls-files '*.so' || true
