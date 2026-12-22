#!/usr/bin/env bash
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
