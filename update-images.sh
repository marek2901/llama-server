#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
podman-compose -f compose.yml pull && podman-compose -f compose.yml up -d --force-recreate
