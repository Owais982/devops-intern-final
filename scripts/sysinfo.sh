#!/usr/bin/env bash
set -euo pipefail

echo "User: $(whoami) (effective UID: $(id -u))"
echo "Hostname: $(hostname)"
echo "Kernel: $(uname -r)"
echo "Date: $(date -Iseconds)"

echo "Disk usage:"
df -h /

echo "Memory usage:"
free -h

if command -v docker >/dev/null 2>&1; then
  if docker info >/dev/null 2>&1; then
    echo "Docker daemon: running"
  else
    echo "Docker daemon: not running"
  fi
else
  echo "Docker: not installed"
fi
