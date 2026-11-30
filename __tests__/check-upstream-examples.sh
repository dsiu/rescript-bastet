#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
  echo "Usage: bash __tests__/check-upstream-examples.sh /path/to/upstream-bastet [revision]" >&2
  exit 2
fi

baseline=030db286f57d2e316897f0600d40b34777eabba6
upstream=$1
shift
if [[ $# == 1 ]]; then
  revision=$(git -C "$upstream" rev-parse --verify --end-of-options "$1^{commit}")
  set -- "$revision"
fi
git -C "$upstream" diff --exit-code --name-status "$baseline" "$@" -- \
  README.md 'examples/*.md'
