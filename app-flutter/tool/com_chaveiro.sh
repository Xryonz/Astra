#!/usr/bin/env bash
set -euo pipefail

if [ "${CI:-}" != "true" ]; then
  echo "este script cria um chaveiro novo e só roda no CI" >&2
  exit 2
fi

printf 'ci' | gnome-keyring-daemon --daemonize --login --components=secrets >/dev/null
exec "$@"
