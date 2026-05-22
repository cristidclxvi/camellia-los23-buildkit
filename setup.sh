#!/usr/bin/env bash
# camellia LOS 23 build environment bring-up on a clean Ubuntu host.
# Usage: ./setup.sh [WORKSPACE_DIR]
#   WORKSPACE_DIR defaults to $HOME/los23/ack_workspace

set -euo pipefail

WORKSPACE="${1:-$HOME/los23/ack_workspace}"
ARCH=$(uname -m)
BUILDKIT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "=== camellia LOS 23 buildkit ==="
echo "Host arch:     $ARCH"
echo "Workspace dir: $WORKSPACE"
echo "Buildkit dir:  $BUILDKIT_DIR"
echo

# ---------------------------------------------------------------------------
echo "[1/7] Installing apt packages"
sudo apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
  build-essential libssl-dev libffi-dev libelf-dev libncurses-dev \
  bison flex bc ccache \
  python3 python3-pip \
  git curl wget unzip \
  unifdef \
  openjdk-17-jdk-headless \
  rsync

# ---------------------------------------------------------------------------
echo "[2/7] Installing Google repo tool"
if ! command -v repo >/dev/null 2>&1; then
  sudo mkdir -p /usr/local/bin
  sudo curl -fsSLo /usr/local/bin/repo https://storage.googleapis.com/git-repo-downloads/repo
  sudo chmod a+x /usr/local/bin/repo
fi
repo --version || true

# ---------------------------------------------------------------------------
echo "[3/7] Configuring git identity (uses noreply email on public artifacts)"
git config --global user.name "cristidclxvi"
git config --global user.email "23016388+cristidclxvi@users.noreply.github.com"
git config --global init.defaultBranch main
git config --global color.ui auto

# ---------------------------------------------------------------------------
echo "[4/7] Creating workspace and syncing ACK common-android15-6.6"
mkdir -p "$WORKSPACE"
cd "$WORKSPACE"
if [ ! -d .repo ]; then
  repo init -u https://android.googlesource.com/kernel/manifest \
            -b common-android15-6.6 --depth=1
fi
repo sync -j16 -c --no-clone-bundle --no-tags

# ---------------------------------------------------------------------------
echo "[5/7] Cloning camellia forks"
KERNEL_DIR="$HOME/los23/android_kernel_xiaomi_camellia"
MODULES_DIR="$HOME/los23/kernel_modules_oneplus_mt6833"
mkdir -p "$HOME/los23"
[ -d "$KERNEL_DIR/.git" ]  || git clone --depth=1 \
  -b android-16-camellia \
  https://github.com/cristidclxvi/android_kernel_xiaomi_camellia.git \
  "$KERNEL_DIR"
[ -d "$MODULES_DIR/.git" ] || git clone --depth=1 \
  -b android-16-camellia \
  https://github.com/cristidclxvi/android_kernel_modules_xiaomi_camellia.git \
  "$MODULES_DIR"

# ---------------------------------------------------------------------------
echo "[6/7] Layering camellia trees into the ACK workspace"
cd "$WORKSPACE"

# Modules tree symlinked into kernel_device_modules-6.6 plus side trees
ln -snf "$MODULES_DIR/kernel/kernel_device_modules-6.6" kernel_device_modules-6.6
ln -snf "$MODULES_DIR/kernel/build/bazel_mgk_rules"    build/bazel_mgk_rules
ln -snf "$MODULES_DIR/kernel/vendor"                   vendor
ln -snf "$MODULES_DIR/kernel/oplus"                    oplus

# kleaf expects //kernel-6.6:modules.bzl - point it at the ACK common kernel.
ln -snf common kernel-6.6

# Top-level build.config.* are referenced by kleaf relatively; mirror them
# from common/ via symlinks (kleaf workspace_setup normally does this).
for cfg in common/build.config.*; do
  [ -e "$cfg" ] && ln -snf "$cfg" "$(basename "$cfg")"
done

# Workspace-level patches
rm -rf "$WORKSPACE/camellia_local"
cp -r "$BUILDKIT_DIR/camellia_local" "$WORKSPACE/camellia_local"

# Pick the right bazelrc for this host
if [ "$ARCH" = "aarch64" ] || [ "$ARCH" = "arm64" ]; then
  cp "$BUILDKIT_DIR/bazelrc.arm64-host" "$WORKSPACE/.bazelrc"
  echo "    arm64 host detected, using Rosetta platform override"
else
  cp "$BUILDKIT_DIR/bazelrc.x86_64-host" "$WORKSPACE/.bazelrc"
  echo "    x86_64 host detected, no platform override needed"
fi

# WORKSPACE is initially a symlink to upstream kleaf - replace with our patched
# file (MTK rules registered before define_kleaf_workspace()).
rm -f "$WORKSPACE/WORKSPACE"
cat > "$WORKSPACE/WORKSPACE" <<"WS_EOF"
# camellia LOS 23 patched WORKSPACE: MTK rules + ACK kleaf.

new_local_repository(
    name = "mgk_internal",
    path = "vendor/mediatek",
    build_file = "//build/bazel_mgk_rules:kleaf/BUILD.internal",
)

new_local_repository(
    name = "mgk_ko",
    path = "vendor/mediatek/kernel_modules",
    build_file = "//build/bazel_mgk_rules:kleaf/BUILD.ko",
)

load("//build/kernel/kleaf:workspace.bzl", "define_kleaf_workspace")
load("//build/bazel_mgk_rules:kleaf/key_value_repo.bzl", "key_value_repo")

key_value_repo(name = "mgk_info")

define_kleaf_workspace()

load("//build/kernel/kleaf:workspace_epilog.bzl", "define_kleaf_workspace_epilog")
define_kleaf_workspace_epilog()
WS_EOF

# Bazel version pin (7.6.1 is last that supports legacy WORKSPACE)
echo "7.6.1" > "$WORKSPACE/.bazelversion"

# ---------------------------------------------------------------------------
echo "[7/7] Done. Setup complete."
echo
echo "To build the customer modules target:"
echo
echo "  cd $WORKSPACE"
echo "  tools/bazel \\"
echo "    --output_user_root=$WORKSPACE/out \\"
echo "    --output_base=$WORKSPACE/out/bazel/output_user_root/output_base \\"
echo "    build \\"
echo "    --experimental_writable_outputs \\"
echo "    --noenable_bzlmod \\"
echo "    --//build/bazel_mgk_rules:kernel_version=6.6 \\"
echo "    //kernel_device_modules-6.6:mgk_64_k66_customer_modules_install.user"
