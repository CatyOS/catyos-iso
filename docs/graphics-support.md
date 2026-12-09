# CatyOS Graphics Support

CatyOS uses the existing Linux kernel and Mesa graphics stack.

## Supported Graphics Drivers

| Manufacturer | Vulkan Driver | Kernel Driver |
|---|---|---|
| Intel | ANV | i915 / xe |
| AMD | RADV | amdgpu |
| NVIDIA | NVK | nouveau |

Hardware compatibility depends on GPU generation,
kernel support and available firmware.

## Packages

- mesa
- vulkan-icd-loader
- vulkan-intel
- vulkan-radeon
- vulkan-nouveau
- vulkan-tools
- mesa-utils

## Hardware Diagnostics

Identify graphics devices:

    lspci -nnk

Verify OpenGL acceleration:

    glxinfo -B

Verify Vulkan support:

    vulkaninfo --summary

Test secondary GPU OpenGL acceleration:

    DRI_PRIME=1 glxinfo -B

Test secondary GPU Vulkan support:

    DRI_PRIME=1 vulkaninfo --summary

## Architecture

Existing Mesa, Nouveau, KDE Plasma and Wayland
integration is preserved.

Fallback boot configurations remain unchanged.

No proprietary NVIDIA drivers or custom graphics
services have been introduced.

Hardware acceleration and hybrid GPU offloading
require consolidated runtime acceptance testing.
