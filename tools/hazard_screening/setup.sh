#!/usr/bin/env bash
# Creates .venv next to this script and installs physrisk. Needs Python 3.11 or later.
set -euo pipefail
cd "$(dirname "$0")"
PYTHON="${PYTHON:-}"
if [[ -z "$PYTHON" ]]; then
  for candidate in python3.13 python3.12 python3.11 python3; do
    if command -v "$candidate" >/dev/null && "$candidate" -c 'import sys; sys.exit(sys.version_info < (3, 11))'; then
      PYTHON="$candidate"; break
    fi
  done
fi
if [[ -z "$PYTHON" ]]; then
  echo "Python 3.11+ not found. Install it (e.g. 'brew install python@3.12') or set PYTHON=/path/to/python3." >&2
  exit 1
fi
"$PYTHON" -m venv .venv
.venv/bin/pip install --quiet --upgrade pip
.venv/bin/pip install --quiet -r requirements.txt
echo "Ready: $(pwd)/.venv/bin/python"
