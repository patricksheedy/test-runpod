# Model scripts

Each `models/*.sh` file is one model set. The filename is the value the user enters in the `MODEL` environment variable.

```text
models/minimax.sh  ->  MODEL=minimax
models/wan22.sh    ->  MODEL=wan22
```

Only `*.sh` files are discovered. The `example.sh.example` file is ignored until it is renamed to `.sh`.

## Script format

A model script only defines `install_models()`.

```bash
#!/usr/bin/env bash
# label: My Model Set
# description: Short description shown in the pod logs and template README
# download_gb: 12.5

install_models() {
  hf_download \
    "Comfy-Org/Some-Repo" \
    "split_files/diffusion_models/model.safetensors" \
    "$MODELS_DIR/diffusion_models" \
    12345678901
}
```

The `# label:`, `# description:`, and `# download_gb:` headers are optional but recommended. `runpod.sh` uses `label` when listing models.

`runpod.sh` handles:

- `MODEL` selection
- ComfyUI installation on first boot (`install-comfy.sh`, which also installs the custom node set)
- `.part` resume
- per-model `.done` stamps
- `FORCE_DOWNLOAD=1`
- starting ComfyUI

## Helpers available inside `install_models()`

| Helper | Purpose |
| --- | --- |
| `hf_download <repo> <source> <dest-dir> [size] [filename]` | Download a Hugging Face file |
| `download_url <url> <dest-file> [size]` | Download any URL |
| `ensure_custom_node <name> <repo> [ref]` | Clone a custom node and install its requirements |
| `$MODELS_DIR` | ComfyUI models directory |
| `require_free_gb <gb> <dir>` | Check free space |

Always pass the file size when you know it. That enables resume checks, verification, and the missing-file stamp check.

If a model needs a custom node, call `ensure_custom_node` inside `install_models()` before downloading the model files.

## Adding a model

1. Copy `example.sh.example` to `wan22.sh`.
2. Change the label, description, and `hf_download` calls.
3. Commit and push.
4. Deploy or restart the pod with `MODEL=wan22`.

No other files need to change. `runpod.sh` discovers the new script automatically.

## Removing a model

Delete the script from `models/` and push. Models already downloaded stay in the volume until you delete them.
