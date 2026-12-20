#!/usr/bin/env bash
# Install the NVIDIA driver for the RTX 5060 Ti (Blackwell) on Debian 13, compute-only:
#   - from NVIDIA's own apt repo (Debian's packages stop at 550, too old for RTX 50 cards)
#   - open kernel modules, built by DKMS (the closed ones don't support Blackwell)
#   - no Xorg driver and no OpenGL/EGL/Vulkan libraries, and nvidia-drm is never loaded,
#     so the desktop cannot use the card: it stays on the iGPU as configured
# Nothing in the existing GPU setup is changed (Xorg iGPU pin, GRUB, vfio files).
#
# Usage: ./install-nvidia-headless.sh [BRANCH]
#   BRANCH  optional, e.g. 620: keep apt on that driver branch instead of following
#           the newest one NVIDIA publishes
set -euo pipefail

REPO=https://developer.download.nvidia.com/compute/cuda/repos/debian13/x86_64
BRANCH=${1:-}

[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

# 1. Kernel headers for DKMS (the meta package keeps them current on kernel upgrades)
apt-get update
apt-get install -y --no-install-recommends wget linux-headers-amd64 "linux-headers-$(uname -r)"

# 2. NVIDIA's apt repository and its signing key
if ! dpkg -s cuda-keyring >/dev/null 2>&1; then
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    wget -nv -O "$tmp/cuda-keyring.deb" "$REPO/cuda-keyring_1.1-1_all.deb"
    dpkg -i "$tmp/cuda-keyring.deb"
fi
apt-get update

# 3. Optionally hold the driver on one branch
if [[ -n $BRANCH ]]; then
    apt-get install -y "nvidia-driver-pinning-$BRANCH"
fi

# 4. Compute-only driver: CUDA/OpenCL/NVENC libraries, nvidia-smi, persistenced, DKMS module.
#    --no-install-recommends guarantees the display stack (nvidia-driver, Xorg driver,
#    GL libraries) is never pulled in. This also blacklists nouveau and rebuilds the initramfs.
apt-get install -y --no-install-recommends nvidia-driver-cuda nvidia-kernel-open-dkms

# 5. Load it now if possible (nouveau on this kernel doesn't know the chip, so the card is free)
echo
if modprobe nvidia && nvidia-smi; then
    echo "NVIDIA driver installed and running."
else
    echo "NVIDIA driver installed. Reboot, then check with: nvidia-smi"
fi
echo "For CUDA development tools install 'cuda-toolkit', not 'cuda' or 'cuda-drivers':"
echo "those pull in the full desktop driver."
