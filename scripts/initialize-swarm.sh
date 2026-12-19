
#!/bin/bash

set -euo pipefail

# ==============================
# 1. Configuration
# ==============================

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TF_DIR="$PROJECT_DIR/terraform"

ADMIN_USER="azureuser"
SSH_KEY="$HOME/.ssh/azure-docker-lab"

MANAGER="docker-manager"
WORKERS=("docker-worker-1" "docker-worker-2")

# ==============================
# 2. Prerequisites
# ==============================

for cmd in terraform jq ssh; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "ERROR: $cmd is not installed."
        exit 1
    fi
done

if [[ ! -f "$SSH_KEY" ]]; then
    echo "ERROR: SSH private key not found."
    exit 1
fi

# ==============================
# 3. Retrieve Terraform outputs
# ==============================

echo "[1/6] Retrieving Terraform outputs..."

PUBLIC_IPS=$(cd "$TF_DIR" && terraform output -json public_ips)
PRIVATE_IPS=$(cd "$TF_DIR" && terraform output -json private_ips)

get_public_ip() {
    jq -er --arg node "$1" '.[$node]' <<< "$PUBLIC_IPS"
}

get_private_ip() {
    jq -er --arg node "$1" '.[$node]' <<< "$PRIVATE_IPS"
}

MANAGER_PUBLIC_IP=$(get_public_ip "$MANAGER")
MANAGER_PRIVATE_IP=$(get_private_ip "$MANAGER")

# ==============================
# 4. SSH helper function
# ==============================

run_ssh() {
    local ip="$1"
    shift

    ssh -i "$SSH_KEY" \
        -o ConnectTimeout=10 \
        "$ADMIN_USER@$ip" "$@"
}

# ==============================
# 5. Verify nodes
# ==============================

echo "[2/6] Verifying Docker nodes..."

for node in "$MANAGER" "${WORKERS[@]}"; do
    ip=$(get_public_ip "$node")

    echo "Checking $node..."

    run_ssh "$ip" 'sudo cloud-init status --wait || true'

    if ! run_ssh "$ip" 'docker info >/dev/null'; then
        echo "ERROR: Docker is unavailable on $node."
        exit 1
    fi

    LIVE_RESTORE=$(run_ssh "$ip" \
        "docker info --format '{{.LiveRestoreEnabled}}'")

    if [[ "$LIVE_RESTORE" != "false" ]]; then
        echo "ERROR: Disable live-restore on $node."
        exit 1
    fi
done

# ==============================
# 6. Initialize manager
# ==============================

echo "[3/6] Initializing Swarm manager..."

SWARM_STATE=$(run_ssh "$MANAGER_PUBLIC_IP" \
    "docker info --format '{{.Swarm.LocalNodeState}}'")

case "$SWARM_STATE" in
    inactive)
        run_ssh "$MANAGER_PUBLIC_IP" \
            "docker swarm init --advertise-addr '$MANAGER_PRIVATE_IP' >/dev/null"
        ;;
    active)
        echo "Swarm is already initialized."
        ;;
    *)
        echo "ERROR: Unexpected Swarm state: $SWARM_STATE"
        exit 1
        ;;
esac

if [[ "$(run_ssh "$MANAGER_PUBLIC_IP" \
    "docker info --format '{{.Swarm.ControlAvailable}}'")" != "true" ]]; then
    echo "ERROR: Expected node is not a Swarm manager."
    exit 1
fi

# ==============================
# 7. Retrieve worker token
# ==============================

echo "[4/6] Retrieving worker join token..."

WORKER_TOKEN=$(run_ssh "$MANAGER_PUBLIC_IP" \
    "docker swarm join-token -q worker")

trap 'unset WORKER_TOKEN' EXIT

# ==============================
# 8. Join workers
# ==============================

echo "[5/6] Configuring worker nodes..."

for node in "${WORKERS[@]}"; do

    public_ip=$(get_public_ip "$node")
    private_ip=$(get_private_ip "$node")

    STATE=$(run_ssh "$public_ip" \
        "docker info --format '{{.Swarm.LocalNodeState}}'")

    case "$STATE" in
        inactive)
            echo "Joining $node..."

            printf '%s\n' "$WORKER_TOKEN" |
                run_ssh "$public_ip" \
                "read -r token; docker swarm join --token \"\$token\" --advertise-addr '$private_ip' '$MANAGER_PRIVATE_IP:2377'"
            ;;

        active)
            NODE_ID=$(run_ssh "$public_ip" \
                "docker info --format '{{.Swarm.NodeID}}'")

            if run_ssh "$MANAGER_PUBLIC_IP" \
                "docker node inspect '$NODE_ID' >/dev/null 2>&1"; then

                echo "$node is already a member of this Swarm."
            else
                echo "ERROR: $node belongs to another Swarm."
                exit 1
            fi
            ;;

        *)
            echo "ERROR: Unexpected Swarm state on $node."
            exit 1
            ;;
    esac
done

unset WORKER_TOKEN

# ==============================
# 9. Verify cluster
# ==============================

echo "[6/6] Verifying Swarm cluster..."

run_ssh "$MANAGER_PUBLIC_IP" "docker node ls"

echo "Swarm bootstrap completed."
