#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
COMFY_DIR="/workspace/runpod-slim/ComfyUI"
MODELS_DIR="$COMFY_DIR/models"
CUSTOM_NODES_DIR="$COMFY_DIR/custom_nodes"
STAMP_DIR="$MODELS_DIR/.presets"

MODEL="${MODEL:-}"
MODEL="${MODEL//[[:space:]]/}"
MODEL="${MODEL,,}"
FORCE_DOWNLOAD="${FORCE_DOWNLOAD:-0}"
HF_TOKEN="${HF_TOKEN:-}"

case "${FORCE_DOWNLOAD,,}" in
  1|true|yes) FORCE_DOWNLOAD=1 ;;
  *) FORCE_DOWNLOAD=0 ;;
esac

TRACKED_FILES=()

log() {
  printf '[models] %s\n' "$*"
}

warn() {
  printf '[models] WARNING: %s\n' "$*" >&2
}

die() {
  printf '[models] ERROR: %s\n' "$*" >&2
  exit 1
}

find_python() {
  if command -v python3.12 >/dev/null 2>&1; then
    printf 'python3.12\n'
  elif command -v python3 >/dev/null 2>&1; then
    printf 'python3\n'
  else
    return 1
  fi
}

PYTHON="$(find_python)" || die "Python 3 was not found."

model_ids() {
  if [ ! -d "$ROOT/models" ]; then
    return 0
  fi

  find "$ROOT/models" -maxdepth 1 -type f -name '*.sh' -printf '%f\n' \
    | sed 's/\.sh$//' \
    | sort
}

model_meta() {
  local id="$1"
  local field="$2"
  local file="$ROOT/models/$id.sh"

  [ -f "$file" ] || return 1
  sed -n "s/^# ${field}:[[:space:]]*//p" "$file" | head -n 1
}

list_models() {
  local ids id label

  ids="$(model_ids)"
  if [ -z "$ids" ]; then
    warn "No model scripts found in $ROOT/models"
    return 1
  fi

  printf 'Available models:\n'
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    label="$(model_meta "$id" label || true)"
    printf '  %-16s %s\n' "$id" "${label:-$id}"
  done <<< "$ids"
}

stage_comfyui() {
  if [ -d "$COMFY_DIR" ]; then
    log "ComfyUI already present"
    return 0
  fi

  if [ ! -d /opt/comfyui-baked ]; then
    die "/opt/comfyui-baked not found. Use the Runpod ComfyUI image."
  fi

  log "Staging ComfyUI into $COMFY_DIR"
  mkdir -p "$(dirname "$COMFY_DIR")"
  mkdir -p "${COMFY_DIR}.incomplete"
  rsync -a --delete /opt/comfyui-baked/ "${COMFY_DIR}.incomplete/"
  mv "${COMFY_DIR}.incomplete" "$COMFY_DIR"
  log "ComfyUI staged"
}

ensure_vhs() {
  local vhs="$CUSTOM_NODES_DIR/ComfyUI-VideoHelperSuite"

  mkdir -p "$CUSTOM_NODES_DIR"

  if [ ! -d "$vhs" ]; then
    log "Installing ComfyUI-VideoHelperSuite"
    if ! git clone --depth 1 \
      https://github.com/Kosinkadink/ComfyUI-VideoHelperSuite.git \
      "$vhs"; then
      warn "Could not clone ComfyUI-VideoHelperSuite"
      return 0
    fi
  fi

  if ! "$PYTHON" -c 'import cv2' >/dev/null 2>&1; then
    "$PYTHON" -m pip install --no-cache-dir opencv-python-headless || \
      warn "Could not install opencv-python-headless"
  fi

  if ! "$PYTHON" -c 'import imageio_ffmpeg' >/dev/null 2>&1; then
    "$PYTHON" -m pip install --no-cache-dir imageio-ffmpeg || \
      warn "Could not install imageio-ffmpeg"
  fi
}

ensure_custom_node() {
  local name="$1"
  local repo="$2"
  local ref="${3:-main}"
  local dir="$CUSTOM_NODES_DIR/$name"
  local marker="$dir/.model-requirements-installed"

  mkdir -p "$CUSTOM_NODES_DIR"

  if [ ! -d "$dir" ]; then
    log "Installing $name"
    if ! git clone --depth 1 --branch "$ref" "$repo" "$dir"; then
      warn "Could not clone $name"
      return 0
    fi
  fi

  if [ -f "$dir/requirements.txt" ] && [ ! -f "$marker" ]; then
    log "Installing requirements for $name"
    if "$PYTHON" -m pip install --no-cache-dir -r "$dir/requirements.txt"; then
      touch "$marker"
    else
      warn "Could not install requirements for $name"
    fi
  fi
}

track() {
  TRACKED_FILES+=("$1")
}

download_file() {
  local url="$1"
  local dest="$2"
  local size="${3:-}"
  local part

  mkdir -p "$(dirname "$dest")"

  if [ "$FORCE_DOWNLOAD" != "1" ] && [ -f "$dest" ]; then
    if [ -z "$size" ] || [ "$(stat -c%s "$dest")" = "$size" ]; then
      log "have $(basename "$dest")"
      track "$dest"
      return 0
    fi
  fi

  part="$dest.part"

  if [ "$FORCE_DOWNLOAD" != "1" ] && [ -n "$size" ] && [ -f "$part" ]; then
    if [ "$(stat -c%s "$part")" = "$size" ]; then
      mv "$part" "$dest"
      log "resumed $(basename "$dest")"
      track "$dest"
      return 0
    fi
  fi

  log "downloading $(basename "$dest")"

  if command -v wget >/dev/null 2>&1; then
    local -a cmd=(
      wget
      -c
      --tries=10
      --waitretry=5
      --timeout=60
      --progress=dot:giga
      -O "$part"
    )
    if [ -n "$HF_TOKEN" ] && [[ "$url" == *huggingface.co* ]]; then
      cmd+=(--header="Authorization: Bearer $HF_TOKEN")
    fi
    cmd+=("$url")
    if ! "${cmd[@]}"; then
      warn "Download failed: $url"
      return 1
    fi
  elif command -v curl >/dev/null 2>&1; then
    local -a cmd=(
      curl
      -fL
      --retry 10
      --retry-delay 5
      --retry-all-errors
      -C -
      -o "$part"
    )
    if [ -n "$HF_TOKEN" ] && [[ "$url" == *huggingface.co* ]]; then
      cmd+=(-H "Authorization: Bearer $HF_TOKEN")
    fi
    cmd+=("$url")
    if ! "${cmd[@]}"; then
      warn "Download failed: $url"
      return 1
    fi
  else
    die "Neither wget nor curl is available."
  fi

  if [ ! -f "$part" ]; then
    warn "Download finished but $part is missing"
    return 1
  fi

  if [ -n "$size" ] && [ "$(stat -c%s "$part")" != "$size" ]; then
    warn "Size mismatch for $(basename "$dest"): expected $size, got $(stat -c%s "$part")"
    return 1
  fi

  mv "$part" "$dest"
  track "$dest"
  log "done $(basename "$dest")"
}

hf_download() {
  local repo="$1"
  local source="$2"
  local dest_dir="$3"
  local size="${4:-}"
  local filename="${5:-}"
  local url

  if [ -z "$filename" ]; then
    filename="$(basename "$source")"
  fi

  url="https://huggingface.co/$repo/resolve/main/$source"
  download_file "$url" "$dest_dir/$filename" "$size"
}

download_url() {
  local url="$1"
  local dest="$2"
  local size="${3:-}"

  download_file "$url" "$dest" "$size"
}

stamp_path() {
  printf '%s/%s.done\n' "$STAMP_DIR" "$MODEL"
}

stamp_ok() {
  local stamp="$1"
  local path size

  [ -f "$stamp" ] || return 1

  while IFS=$'\t' read -r path size; do
    [ -n "$path" ] || continue
    [ -f "$path" ] || return 1
    if [ -n "$size" ] && [ "$(stat -c%s "$path")" != "$size" ]; then
      return 1
    fi
  done < "$stamp"

  return 0
}

write_stamp() {
  local stamp="$1"
  local path

  mkdir -p "$STAMP_DIR"
  : > "$stamp"

  for path in "${TRACKED_FILES[@]+"${TRACKED_FILES[@]}"}"; do
    printf '%s\t%s\n' "$path" "$(stat -c%s "$path")" >> "$stamp"
  done
}

require_free_gb() {
  local need_gb="$1"
  local dir="$2"
  local free_bytes need_bytes

  mkdir -p "$dir"
  free_bytes="$(df -PB1 "$dir" | awk 'NR==2 {print $4}')"
  need_bytes=$(( need_gb * 1000 * 1000 * 1000 ))

  if [ "$free_bytes" -lt "$need_bytes" ]; then
    die "Need ${need_gb} GB free at $dir, have $(( free_bytes / 1000000000 )) GB"
  fi
}

main() {
  if [ -z "$MODEL" ] || [ "$MODEL" = "change-me" ]; then
    warn "MODEL is not set. Set MODEL to one of the available models."
    list_models || true
    exit 1
  fi

  if [[ ! "$MODEL" =~ ^[a-z0-9][a-z0-9._-]*$ ]]; then
    warn "Invalid MODEL: $MODEL"
    list_models || true
    exit 1
  fi

  local script="$ROOT/models/$MODEL.sh"
  if [ ! -f "$script" ]; then
    warn "Unknown MODEL: $MODEL"
    list_models || true
    exit 1
  fi

  local label
  label="$(model_meta "$MODEL" label || true)"
  log "Selected model: ${label:-$MODEL} ($MODEL)"

  stage_comfyui
  ensure_vhs
  mkdir -p "$MODELS_DIR" "$STAMP_DIR"

  local stamp
  stamp="$(stamp_path)"

  if [ "$FORCE_DOWNLOAD" != "1" ] && stamp_ok "$stamp"; then
    log "Models already installed; skipping downloads"
  else
    require_free_gb 10 "$MODELS_DIR"
    TRACKED_FILES=()

    # shellcheck source=/dev/null
    source "$script"

    if ! declare -F install_models >/dev/null; then
      die "$script does not define install_models()"
    fi

    install_models
    write_stamp "$stamp"
    log "Model installation complete"
  fi

  if [ ! -x /start.sh ]; then
    die "/start.sh not found. This script must run in the Runpod ComfyUI image."
  fi

  log "Starting ComfyUI"
  exec /start.sh
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
