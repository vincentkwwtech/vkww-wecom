#!/usr/bin/env bash
set -euo pipefail

WECOM_DATA="${WECOM_DATA:-$HOME/.wecom}"
COMPOSE_DIR="$(cd "$(dirname "$0")" && pwd)"

# Ensure data directories exist
for dir in wine wxwork; do
  if [ ! -d "$WECOM_DATA/$dir" ]; then
    echo "Creating $WECOM_DATA/$dir"
    mkdir -p "$WECOM_DATA/$dir"
  fi
done

# Migrate from Docker named volumes if data dirs are empty
if [ -z "$(ls -A "$WECOM_DATA/wine" 2>/dev/null)" ]; then
  for vol in wecom_wecom-wine wecom_wecom-config; do
    src="/var/lib/docker/volumes/${vol}/_data"
    if sudo test -d "$src" 2>/dev/null; then
      echo "Migrating $vol -> $WECOM_DATA/wine"
      sudo cp -a "$src/." "$WECOM_DATA/wine/"
      sudo chown -R "$(id -u):$(id -g)" "$WECOM_DATA/wine"
      break
    fi
  done
fi

if [ -z "$(ls -A "$WECOM_DATA/wxwork" 2>/dev/null)" ]; then
  src="/var/lib/docker/volumes/wecom_wecom-wxwork/_data"
  if sudo test -d "$src" 2>/dev/null; then
    echo "Migrating wecom_wecom-wxwork -> $WECOM_DATA/wxwork"
    sudo cp -a "$src/." "$WECOM_DATA/wxwork/"
    sudo chown -R "$(id -u):$(id -g)" "$WECOM_DATA/wxwork"
  fi
fi

export WECOM_DATA
cd "$COMPOSE_DIR"
exec docker compose up -d "$@"
