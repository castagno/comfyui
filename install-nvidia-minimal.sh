#!/bin/bash
set -euo pipefail

REPO=https://developer.download.nvidia.com/compute/cuda/repos/debian13/x86_64

# 1. Kernel headers for DKMS (the meta package keeps them current on kernel upgrades)

sudo apt update
sudo apt install -y --no-install-recommends wget linux-headers-amd64 "linux-headers-$(uname -r)"

# 2. NVIDIA's apt repository and its signing key

if ! dpkg -s cuda-keyring >/dev/null 2>&1; then
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    wget -nv -O "$tmp/cuda-keyring.deb" "$REPO/cuda-keyring_1.1-1_all.deb"
    sudo dpkg -i "$tmp/cuda-keyring.deb"
fi

# 3. Compute-only driver: CUDA/OpenCL/NVENC libraries, nvidia-smi, persistenced, DKMS module.
#    --no-install-recommends guarantees the display stack (nvidia-driver, Xorg driver,
#    GL libraries) is never pulled in. This also blacklists nouveau and rebuilds the initramfs.

sudo apt update
sudo apt install -y --no-install-recommends nvidia-driver-cuda nvidia-kernel-open-dkms cuda-toolkit

echo "NVIDIA driver installed. Reboot, then check with: nvidia-smi"
echo "For CUDA development tools install 'cuda-toolkit', not 'cuda' or 'cuda-drivers':"
echo "those pull in the full desktop driver."
