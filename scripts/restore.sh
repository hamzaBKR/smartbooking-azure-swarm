#!/bin/bash

set -euo pipefail

# Configuration
ARCHIVE="${1:?Usage: restore.sh ARCHIVE NEW_VOLUME}"
VOLUME="${2:?Please specify a new volume name}"

# Verify backup files
if [ ! -f "$ARCHIVE" ] || [ ! -f "$ARCHIVE.sha256" ]; then
    echo "ERROR: Archive or checksum file not found."
    exit 1
fi

# Resolve archive location
BACKUP_DIR=$(cd "$(dirname "$ARCHIVE")" && pwd)

if [[ "$(uname -s)" == MINGW* || "$(uname -s)" == MSYS* ]]; then
    BACKUP_DIR=$(cd "$BACKUP_DIR" && pwd -W)
    export MSYS_NO_PATHCONV=1
fi
BACKUP_FILE=$(basename "$ARCHIVE")

# Verify backup integrity
echo "Verifying backup integrity..."

cd "$BACKUP_DIR"
sha256sum -c "$BACKUP_FILE.sha256"

# Protect existing volumes
if docker volume inspect "$VOLUME" > /dev/null 2>&1; then
    echo "ERROR: Volume $VOLUME already exists."
    exit 1
fi

# Create recovery volume
echo "Creating recovery volume..."
docker volume create "$VOLUME"

# Restore data
echo "Restoring data..."

docker run --rm --network none \
    --mount "type=volume,source=$VOLUME,target=/restore" \
    --mount "type=bind,source=$BACKUP_DIR,target=/backup,readonly" \
    alpine:3.23 \
    tar -xzpf "/backup/$BACKUP_FILE" -C /restore

echo "Archive extraction completed successfully."
echo "Restored volume: $VOLUME"
echo "Start a test Redis container to validate the data."