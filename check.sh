#!/usr/bin/env bash
# Health check: exit 0 = healthy. Runs `ruff check .` and `pytest`.
# Uses ./venv (created with `make install` if missing); if ruff and pytest are
# already on PATH (e.g. CI), uses those instead. No network or secrets needed:
# the tests run with sockets disabled.
set -euo pipefail
cd "$(dirname "$0")"

if [ -x venv/bin/ruff ] && [ -x venv/bin/pytest ]; then
    bin=venv/bin/
elif [ -z "${CHECK_USE_VENV:-}" ] && command -v ruff >/dev/null && command -v pytest >/dev/null; then
    bin=
else
    echo "check.sh: no usable environment, running make install" >&2
    make install
    bin=venv/bin/
fi

echo "== ruff check ."
"${bin}ruff" check .
echo "== pytest"
"${bin}pytest"
echo "check.sh: OK"
