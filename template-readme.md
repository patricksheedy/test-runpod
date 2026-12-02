# ComfyUI Model Presets

This template installs a ComfyUI model set on first boot. Set the `MODEL` environment variable when you deploy the pod.

## Choose a model

| `MODEL` | Model set |
| --- | --- |
| `minimax` | MiniMax H3 Character Swap |

If `MODEL` is empty or unknown, the pod logs list the available models and the script exits before starting ComfyUI.

## First boot

The first boot downloads the selected models before ComfyUI starts. The ComfyUI port will return `502` until the download finishes. Interrupted downloads resume automatically.

Later boots skip completed downloads using a per-model stamp in `/workspace/runpod-slim/ComfyUI/models/.presets/`.

## Access

| Port | Service | Notes |
| --- | --- | --- |
| `8188` | ComfyUI | Main UI |
| `8080` | FileBrowser | `admin` / `adminadmin12` by default |
| `8888` | JupyterLab | Token from `JUPYTER_PASSWORD` or the pod logs |
| `22` | SSH | `PUBLIC_KEY` or the password in the pod logs |

## Adding model sets

Add a new script to the `models/` directory in the source repository, commit, and push. Then restart or deploy with the new `MODEL` value.

Source: https://github.com/patricksheedy/test-runpod
