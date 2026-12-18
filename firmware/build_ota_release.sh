#!/usr/bin/env sh
set -eu
cd "$(dirname "$0")"
python3 -m pip install -r requirements-ota.txt
python3 build_firmware.py "$@"
