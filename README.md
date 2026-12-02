# ComfyUI Runpod Model Presets

A single Runpod template that installs a ComfyUI model set on boot. The user picks the model by setting the `MODEL` environment variable when deploying the template.

No custom Docker image, no local installer, and no per-model templates.

For the short version, see [`README-setup.md`](README-setup.md).

## How it works

1. The Runpod template uses the official ComfyUI image.
2. Its start command clones or pulls this repo into `/workspace/comfyui-runpod`.
3. It runs `runpod.sh`.
4. `runpod.sh` reads `MODEL`, stages ComfyUI, installs VideoHelperSuite, sources `models/$MODEL.sh`, downloads the models, and then starts ComfyUI with `/start.sh`.

The repo and models live on the persistent `/workspace` volume. Later boots skip completed downloads.

## Repo layout

```text
.
├── runpod.sh            # pod bootstrap + download helpers
├── template-readme.md   # copy-paste README for the Runpod template
├── README-setup.md      # quick setup checklist
├── README.md
├── LICENSE
├── .gitattributes
├── .gitignore
└── models/
    ├── README.md
    ├── example.sh.example
    └── minimax.sh
```

## Runpod template

Create one template in the Runpod console with these settings:

| Setting | Value |
| --- | --- |
| Name | `ComfyUI - Model Presets` |
| Image | `runpod/comfyui:3.0.0-comfyuiv0.45.0-cuda12.8` |
| Container disk | 100 GB |
| Volume | 100 GB at `/workspace` |
| Ports | `8188/http`, `8080/http`, `8888/http`, `22/tcp` |
| Entrypoint | `/bin/bash -c` |
| Environment | `MODEL=minimax`, `REPO_URL=https://github.com/patricksheedy/test-runpod.git`, `REPO_REF=main` |

Start command:

```bash
R=/workspace/comfyui-runpod; REF=${REPO_REF:-main}; if [ -d "$R/.git" ]; then git -C "$R" remote set-url origin "$REPO_URL"; git -C "$R" fetch --depth 1 origin "$REF" && git -C "$R" reset --hard FETCH_HEAD; else rm -rf "$R"; git clone --depth 1 --branch "$REF" "$REPO_URL" "$R"; fi; exec bash "$R/runpod.sh"
```

The start command deliberately has no commas. `runpodctl` splits start commands on commas.

For an RTX 5090 or B200, use the CUDA 13 image:

```text
runpod/comfyui:3.0.0-comfyuiv0.45.0-cuda13.0
```

## Deploying

1. Find the template in Runpod.
2. At deploy time, open **Environment Variables**.
3. Set:

```text
MODEL=minimax
```

4. Deploy.

`MODEL=minimax` runs `models/minimax.sh`. To load another set later, change `MODEL` to another script name.

If `MODEL` is empty, `change-me`, or unknown, the pod logs list the available models and the script exits.

## First boot

MiniMax H3 downloads about 54.4 GB:

| File | Directory | Size |
| --- | --- | ---: |
| `minimax_h3_ref2va_pruned_int8_convrot.safetensors` | `diffusion_models` | 20.97 GB |
| `qwen3vl_32b_minimax_h3_int8_convrot.safetensors` | `text_encoders` | 27.14 GB |
| `minimax_h3_sol_vae_int8_convrot.safetensors` | `vae` | 1.99 GB |
| `minimax_h3_audio_vae_fp32.safetensors` | `vae` | 0.61 GB |
| `sam3.1_multiplex_fp16.safetensors` | `checkpoints` | 1.75 GB |
| `pika_h3_flex_ref2va_v1_bf16.safetensors` | `loras` | 1.96 GB |

The ComfyUI port returns `502` until the download finishes. Expect 10–30 minutes depending on Hugging Face speed. Interrupted downloads resume from `.part` files.

Each model writes a stamp to `models/.presets/<model>.done`. Later boots skip that model if every file is still present.

To force a redownload, set `FORCE_DOWNLOAD=1` on the pod and restart.

## Adding a model

Copy the example:

```bash
cp models/example.sh.example models/wan22.sh
```

Edit the header and the `hf_download` calls, then commit and push:

```bash
git add models/wan22.sh
git commit -m "Add WAN 2.2 T2V"
git push
```

Restart or deploy with:

```text
MODEL=wan22
```

No other files need to change. `runpod.sh` discovers `models/*.sh` automatically.

See [`models/README.md`](models/README.md) for the script contract.

## Model script format

```bash
#!/usr/bin/env bash
# label: WAN 2.2 T2V 14B
# description: WAN 2.2 text-to-video
# download_gb: 35.6

install_models() {
  hf_download \
    "Comfy-Org/Wan_2.2_ComfyUI_Repackaged" \
    "split_files/diffusion_models/wan2.2_t2v_high_noise_14B_fp8_scaled.safetensors" \
    "$MODELS_DIR/diffusion_models" \
    14293923632
}
```

`runpod.sh` provides `hf_download`, `download_url`, `ensure_custom_node`, `require_free_gb`, and `$MODELS_DIR`.

## Useful pod environment variables

| Variable | Purpose |
| --- | --- |
| `MODEL` | Script name in `models/` without `.sh` |
| `FORCE_DOWNLOAD=1` | Redownload models even if the stamp is valid |
| `HF_TOKEN` | Optional Hugging Face token for gated repos |

## Access

| Port | Service | Notes |
| --- | --- | --- |
| `8188` | ComfyUI | Main UI |
| `8080` | FileBrowser | `admin` / `adminadmin12` by default |
| `8888` | JupyterLab | Token from `JUPYTER_PASSWORD` or the pod logs |
| `22` | SSH | `PUBLIC_KEY` or the password in the pod logs |

Change `FILEBROWSER_PASSWORD` if the pod will be running for a while.

## Troubleshooting

### `MODEL is not set`

Set `MODEL` in the template or at deploy time. Example: `MODEL=minimax`.

### `Unknown MODEL`

The script name does not exist in `models/`. The pod logs list the available names.

### ComfyUI returns 502

Normal during first boot. Models are downloading. Check the logs for `[models] downloading`, `[models] done`, and `[models] Model installation complete`.

### A download failed

Restart the pod. `.part` files resume. The stamp is only written after `install_models()` succeeds.

### Out of memory

Lower the resolution or frame count, or use a GPU with more VRAM. The default MiniMax workflow is 960×544 with 124 frames.

### Disk full

Use a 100 GB volume for MiniMax alone. If you add more model sets to the same volume, use 150–200 GB. Models are not deleted automatically when you switch `MODEL`.

### VideoHelperSuite is missing

Check the logs for `Installing ComfyUI-VideoHelperSuite`. You can also install it from ComfyUI Manager and restart.

### The pod is using old model code

The start command pulls the repo on boot. On an existing pod:

```bash
cd /workspace/comfyui-runpod
git pull
```

## Security

The ComfyUI HTTP proxy URL is public. Stop or terminate the pod when you are done. Change `FILEBROWSER_PASSWORD` from the default if the pod will run for a while.

## License

MIT
