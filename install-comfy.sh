#!/usr/bin/env bash
set -eo pipefail

# Installs ComfyUI into /workspace/ComfyUI with the Runpod image's Python 3.12.
# No conda and no venv: packages go into the global Python. PyTorch ships with the
# image and is never downloaded again.
#
# comfy-cli's --workspace is the ComfyUI folder itself (it clones the repo there),
# so every comfy command below is pointed at $COMFY_DIR, not at its parent.
#
# Safe to re-run. A pod stop/start gives a fresh container, so the global packages
# are gone while /workspace keeps the ComfyUI checkout and custom nodes. The script
# notices that and installs the packages again from the on-volume pip/uv cache.

WORKSPACE="${WORKSPACE:-/workspace}"
ROOT="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
COMFY_DIR="$WORKSPACE/ComfyUI"
LAUNCH_SCRIPT="$WORKSPACE/run.sh"

CUSTOM_NODES=(
#  ComfyUI-KJNodes
  rgthree-comfy
#  ComfyUI-Easy-Use
#  comfyui-impact-pack
#  comfyui-impact-subpack
#  ComfyUI_essentials
#  comfyui-videohelpersuite
#  ComfyUI_UltimateSDUpscale
#  https://github.com/ClownsharkBatwing/RES4LYF
#  https://github.com/xmarre/ComfyUI-Spectrum-MiniMax-H3
)

log() {
  printf '[comfy] %s\n' "$*"
}

if command -v comfy >/dev/null 2>&1 && [ -f "$COMFY_DIR/main.py" ]; then
  log "ComfyUI already installed at $COMFY_DIR"
  exit 0
fi

RESTORE=0
if [ -d "$COMFY_DIR/.git" ]; then
  RESTORE=1
  log "ComfyUI checkout found at $COMFY_DIR; restoring Python packages"
fi

# matrix-nio is just to remove some warnings on startup
pip install comfy-cli triton matrix-nio

# --fast-deps is deliberately not used: it resolves a lockfile from PyPI, which
# replaces the image's torch as soon as PyPI has a newer release. The pip path
# leaves already-installed packages alone.
log "Installing ComfyUI (keeping the image's PyTorch)"
comfy --workspace="$COMFY_DIR" --skip-prompt install --nvidia --skip-torch-or-directml

if [ "$RESTORE" = 1 ]; then
  log "Restoring custom node dependencies"
  comfy --workspace="$COMFY_DIR" node uv-sync || log "WARNING: could not restore custom node dependencies"
fi

log "Installing custom nodes"
comfy --workspace="$COMFY_DIR" node install --uv-compile --exit-on-fail "${CUSTOM_NODES[@]}"

# RGThree setting to create nested file selector in nodes
if [ -d "$COMFY_DIR/custom_nodes/rgthree-comfy" ]; then
  cp "$ROOT/config/rgthree_config.json" "$COMFY_DIR/custom_nodes/rgthree-comfy/"
fi

python3 -c 'import torch; print(f"[comfy] torch {torch.__version__} | cuda {torch.version.cuda} | gpu available: {torch.cuda.is_available()}")'

cat << EOF > "$LAUNCH_SCRIPT"
#!/usr/bin/env bash
set -eo pipefail

comfy --workspace="$COMFY_DIR" launch -- --listen 0.0.0.0 --port 8188
EOF

chmod +x "$LAUNCH_SCRIPT"

log "Done. Start ComfyUI with: $LAUNCH_SCRIPT"
