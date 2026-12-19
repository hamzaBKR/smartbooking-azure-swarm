
#!/bin/bash

set -euo pipefail

# ==============================
# 1. Configuration
# ==============================

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

TF_DIR="$PROJECT_DIR/terraform"
STACK_FILE="$PROJECT_DIR/deployment/stack.yaml"
NGINX_CONFIG="$PROJECT_DIR/nginx/nginx.conf"

ADMIN_USER="azureuser"
SSH_KEY="$HOME/.ssh/azure-docker-lab"

STACK_NAME="smartbooking"
REMOTE_DIR="smartbooking-deploy"
STORAGE_NODE="docker-worker-2"

# ==============================
# 2. Verify prerequisites
# ==============================

for cmd in terraform jq ssh scp; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "ERROR: $cmd is not installed."
        exit 1
    fi
done

for file in "$STACK_FILE" "$NGINX_CONFIG" "$SSH_KEY"; do
    if [[ ! -s "$file" ]]; then
        echo "ERROR: Missing or empty file: $file"
        exit 1
    fi
done

# ==============================
# 3. Retrieve manager IP
# ==============================

echo "[1/7] Retrieving manager IP..."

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

echo "[2/7] Verifying Swarm manager..."

IS_MANAGER=$(run_manager \
    "docker info --format '{{.Swarm.ControlAvailable}}'")

if [[ "$IS_MANAGER" != "true" ]]; then
    echo "ERROR: Target is not a Swarm manager."
    exit 1
fi

run_manager "docker node ls"

# ==============================
# 5. Verify Docker secrets
# ==============================

echo "[3/7] Verifying required secrets..."

for secret in redis_password flask_secret_key admin_password; do
    if ! run_manager \
        "docker secret inspect '$secret' >/dev/null"; then

        echo "ERROR: Missing secret: $secret"
        exit 1
    fi
done

# ==============================
# 6. Configure storage node
# ==============================

echo "[4/7] Configuring Redis placement..."

NODE_STATE=$(run_manager \
    "docker node inspect '$STORAGE_NODE' --format '{{.Status.State}}/{{.Spec.Availability}}'")

if [[ "$NODE_STATE" != "ready/active" ]]; then
    echo "ERROR: Storage node is not ready and active."
    exit 1
fi

run_manager \
    "docker node update --label-add storage=redis '$STORAGE_NODE'"

# ==============================
# 7. Transfer deployment files
# ==============================

echo "[5/7] Transferring deployment files..."

run_manager \
    "mkdir -p '$REMOTE_DIR/deployment' '$REMOTE_DIR/nginx'"

scp -i "$SSH_KEY" \
    "$STACK_FILE" \
    "$ADMIN_USER@$MANAGER_IP:$REMOTE_DIR/deployment/stack.yaml"

scp -i "$SSH_KEY" \
    "$NGINX_CONFIG" \
    "$ADMIN_USER@$MANAGER_IP:$REMOTE_DIR/nginx/nginx.conf"

# ==============================
# 8. Validate and deploy
# ==============================

echo "[6/7] Validating stack configuration..."

run_manager \
    "cd '$REMOTE_DIR/deployment' &&
     docker stack config -c stack.yaml >/dev/null"

echo "Deploying SmartBooking..."

run_manager \
    "cd '$REMOTE_DIR/deployment' &&
     docker stack deploy -c stack.yaml '$STACK_NAME'"

# ==============================
# 9. Verify deployment
# ==============================

echo "[7/7] Displaying deployment status..."

run_manager "docker stack ls"
run_manager "docker stack services '$STACK_NAME'"
run_manager "docker stack ps '$STACK_NAME' --no-trunc"

echo "Stack deployment submitted."
echo "Verify service convergence before testing the application."
