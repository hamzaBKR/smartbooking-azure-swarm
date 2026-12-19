#!/bin/bash

set -euo pipefail

ADMIN_USER="${1:-azureuser}"

export DEBIAN_FRONTEND=noninteractive

# 1. Update package indexes
echo "[1/8] Updating package indexes..."

apt-get update

# 2. Install prerequisites
echo "[2/8] Installing prerequisites..."

apt-get install -y \
    ca-certificates \
    curl

# 3. Configure Docker GPG key
echo "[3/8] Configuring Docker GPG key..."

install -m 0755 -d /etc/apt/keyrings

curl -fsSL \
    https://download.docker.com/linux/ubuntu/gpg \
    -o /etc/apt/keyrings/docker.asc

chmod a+r /etc/apt/keyrings/docker.asc

# 4. Configure Docker repository
echo "[4/8] Configuring Docker repository..."

. /etc/os-release

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $VERSION_CODENAME stable" \
    > /etc/apt/sources.list.d/docker.list

apt-get update

# 5. Install Docker components
echo "[5/8] Installing Docker Engine..."

apt-get install -y \
    docker-ce \
    docker-ce-cli \
    containerd.io \
    docker-buildx-plugin \
    docker-compose-plugin

# 6. Configure Docker daemon
echo "[6/8] Configuring Docker daemon..."

mkdir -p /etc/docker

cat > /etc/docker/daemon.json <<'EOF'
{
    "log-driver": "json-file",
    "log-opts": {
        "max-size": "10m",
        "max-file": "3"
    },
    "live-restore": false
}
EOF

dockerd --validate \
    --config-file=/etc/docker/daemon.json

# 7. Enable Docker services
echo "[7/8] Enabling Docker services..."

systemctl enable --now containerd
systemctl enable --now docker
systemctl restart docker

usermod -aG docker "$ADMIN_USER"

if [[ "$EUID" -ne 0 ]]; then
    echo "ERROR: Run this script as root or with sudo."
    exit 1
fi

if ! id "$ADMIN_USER" >/dev/null 2>&1; then
    echo "ERROR: User $ADMIN_USER does not exist."
    exit 1
fi

# 8. Verify installation
echo "[8/8] Verifying installation..."

docker version
docker compose version

systemctl is-active docker
systemctl is-active containerd

docker run --rm hello-world

echo "Docker installation completed successfully."
