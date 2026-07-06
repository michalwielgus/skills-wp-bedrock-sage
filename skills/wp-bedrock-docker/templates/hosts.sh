#!/usr/bin/env bash
#
# Ensure the project's local domain(s) resolve to 127.0.0.1 via /etc/hosts.
# Prompts for the sudo password when a terminal is attached.
#
# Usage:
#   bin/hosts.sh                     # host from APP_HOST in .env
#   bin/hosts.sh extra.domain.test   # explicit host(s)
#
# Idempotent. macOS bash 3.2 compatible.

set -euo pipefail
cd "$(cd "$(dirname "$0")/.." && pwd)"

HOSTS=("$@")
if [ ${#HOSTS[@]} -eq 0 ]; then
  # shellcheck disable=SC1091
  source .env
  if [ -z "${APP_HOST:-}" ]; then
    echo "✖ APP_HOST not set in .env — run bin/up.sh first or pass a host explicitly" >&2
    exit 1
  fi
  HOSTS=("$APP_HOST")
fi

STATUS=0
for H in "${HOSTS[@]}"; do
  if grep -qE "[[:space:]]${H}($|[[:space:]])" /etc/hosts; then
    echo "✔ ${H} already in /etc/hosts"
    continue
  fi

  echo "→ adding ${H} to /etc/hosts (sudo password may be required)"
  if printf '127.0.0.1 %s\n' "$H" | sudo tee -a /etc/hosts >/dev/null; then
    echo "✔ added: 127.0.0.1 ${H}"
  else
    echo "⚠ Failed — run manually: echo '127.0.0.1 ${H}' | sudo tee -a /etc/hosts" >&2
    STATUS=1
  fi
done

exit "$STATUS"
