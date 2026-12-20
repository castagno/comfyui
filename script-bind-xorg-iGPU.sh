#!/bin/bash

set -euo pipefail

XORG_CONF=/etc/X11/xorg.conf.d/10-bind-xorg-igpu.conf
IGPU_BUSID="PCI:23:0:0" # AMD iGPU 0000:17:00.0 (Xorg wants decimal)

# pin Xorg (LightDM) to the iGPU
mkdir -p "$(dirname "$XORG_CONF")"
cat > "$XORG_CONF" <<CONF
# Keep the desktop on the AMD iGPU; the NVIDIA card belongs to vfio-pci.
Section "Device"
    Identifier "iGPU"
    Driver     "amdgpu"
    BusID      "$IGPU_BUSID"
EndSection
CONF
echo "Wrote $XORG_CONF"
