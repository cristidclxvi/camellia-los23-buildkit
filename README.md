# camellia LOS 23 buildkit

Setup scripts and workspace-level patches for building LineageOS 23 (Android 16)
on the Xiaomi Redmi Note 10 5G (`camellia`, MediaTek MT6833 / Dimensity 700).

## What this repo is

The kernel and modules source live in their own forks:

- Kernel: `cristidclxvi/android_kernel_xiaomi_camellia` branch `android-16-camellia`
- Modules: `cristidclxvi/android_kernel_modules_xiaomi_camellia` branch `android-16-camellia`

This repo holds the **glue** that turns those two forks plus the upstream ACK
common-android15-6.6 manifest into a working Bazel/kleaf build environment:

- `setup.sh` - one-shot environment bring-up on a clean Ubuntu host
- `.bazelrc.template` - workspace-level Bazel config (gets copied into the ACK workspace)
- `camellia_local/` - workspace-level platform definitions (used on arm64 hosts via Rosetta)

## Hosts

Tested on:

- Ubuntu 22.04 arm64 inside OrbStack on Apple Silicon (M5) - uses Rosetta to run
  the linux-x86 kleaf hermetic toolchain. setup.sh enables the platform override.
- Ubuntu 22.04 amd64 on i7-8700 + 128 GB RAM (Hetzner) - native x86_64. No override.

setup.sh detects the host architecture via `uname -m`.

## Usage

```
git clone https://github.com/cristidclxvi/camellia-los23-buildkit.git
cd camellia-los23-buildkit
./setup.sh
```

When setup completes, follow the printed `tools/bazel build ...` command.

## What the build produces

The current target is `mgk_64_k66_customer_modules_install.user` which produces
the device-modules .ko set. Once that compiles cleanly we move on to vmlinux +
DTBO + LineageOS userspace build.
