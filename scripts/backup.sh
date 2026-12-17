#!/bin/bash

set -euo pipefail

# Configuration
VOLUME="${1:?Usage: backup.sh VOLUME [BACKUP_DIR]}"
BACKUP_DIR="${2:-./backups}"
TIMESTAMP=$(date +%Y%m%d-%H%M%S)
BACKUP_FILE="${VOLUME}-${TIMESTAMP}.tar.gz"

# Restrict file permissions
umask 077

# Verify that the volume exists
docker volume inspect "$VOLUME" > /dev/null

# Ensure that the volume is not being used
if [ -n "$(docker ps -q --filter "volume=$VOLUME")" ]; then
    echo "ERROR: Stop containers using this volume first."
    exit 1
fi

# Prepare backup directory
mkdir -p "$BACKUP_DIR"
BACKUP_DIR=$(cd "$BACKUP_DIR" && pwd)

if [[ "$(uname -s)" == MINGW* || "$(uname -s)" == MSYS* ]]; then
    BACKUP_DIR=$(cd "$BACKUP_DIR" && pwd -W)
    export MSYS_NO_PATHCONV=1
fi

echo "Starting backup of $VOLUME..."

# Create backup archive
docker run --rm --network none \
    --mount "type=volume,source=$VOLUME,target=/source,readonly" \
    --mount "type=bind,source=$BACKUP_DIR,target=/backup" \
    alpine:3.23 \
    tar -czf "/backup/$BACKUP_FILE" -C /source .

# Generate and verify checksum
cd "$BACKUP_DIR"

sha256sum "$BACKUP_FILE" > "$BACKUP_FILE.sha256"
sha256sum -c "$BACKUP_FILE.sha256"

echo "Backup completed successfully."
echo "Archive: $BACKUP_DIR/$BACKUP_FILE"