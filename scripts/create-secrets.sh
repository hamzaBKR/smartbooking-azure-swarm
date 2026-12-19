
#!/bin/bash

set -euo pipefail

# ==============================
# 1. Configuration
# ==============================

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

TF_DIR="$PROJECT_DIR/terraform"
SECRETS_DIR="$PROJECT_DIR/secrets"

ADMIN_USER="azureuser"
SSH_KEY="$HOME/.ssh/azure-docker-lab"

SECRETS=(
    "redis_password"
    "flask_secret_key"
    "admin_password"
)

# ==============================
# 2. Verify prerequisites
# ==============================

for cmd in terraform jq ssh; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "ERROR: $cmd is not installed."
        exit 1
    fi
done

if [[ ! -f "$SSH_KEY" ]]; then
    echo "ERROR: SSH key not found."
    exit 1
fi

for secret in "${SECRETS[@]}"; do
    if [[ ! -s "$SECRETS_DIR/$secret" ]]; then
        echo "ERROR: Missing or empty secret: $secret"
        exit 1
    fi

    if [[ -z "$(tr -d '\r\n' < "$SECRETS_DIR/$secret")" ]]; then
        echo "ERROR: Secret has no usable content: $secret"
        exit 1
    fi
done

# ==============================
# 3. Retrieve manager address
# ==============================

echo "[1/4] Retrieving manager public IP..."

MANAGER_IP=$(cd "$TF_DIR" &&
    terraform output -json public_ips |
    jq -er '."docker-manager"')

run_manager() {
    ssh -i "$SSH_KEY" \
        -o ConnectTimeout=10 \
        "$ADMIN_USER@$MANAGER_IP" "$@"
}

# ==============================
# 4. Verify Swarm manager
# ==============================

echo "[2/4] Verifying Swarm manager..."

IS_MANAGER=$(run_manager \
    "docker info --format '{{.Swarm.ControlAvailable}}'")

if [[ "$IS_MANAGER" != "true" ]]; then
    echo "ERROR: Target is not a Swarm manager."
    exit 1
fi

# ==============================
# 5. Create Docker secrets
# ==============================

echo "[3/4] Creating Docker secrets..."

EXISTING_SECRETS=$(run_manager \
    "docker secret ls --format '{{.Name}}'")

for secret in "${SECRETS[@]}"; do

    if grep -Fxq "$secret" <<< "$EXISTING_SECRETS"; then
        echo "Secret $secret already exists. Skipping."
    else
        echo "Creating secret: $secret"

        tr -d '\r\n' < "$SECRETS_DIR/$secret" |
            run_manager "docker secret create '$secret' -" >/dev/null

        echo "Secret $secret created successfully."
    fi

done

# ==============================
# 6. Verify secrets
# ==============================

echo "[4/4] Verifying Docker secrets..."

run_manager "docker secret ls"

echo "Secret initialization completed."
