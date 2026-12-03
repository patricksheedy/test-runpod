# ComfyUI Model Presets

This template installs a ComfyUI model set on first boot. Set the `MODEL` environment variable when you deploy the pod.

## Choose a model

| `MODEL` | Model set |
| --- | --- |
| `minimax` | MiniMax H3 Character Swap |

If `MODEL` is empty or unknown, the pod logs list the available models and the script exits before starting ComfyUI.

## First boot

The first boot installs ComfyUI into `/workspace/ComfyUI` and then downloads the selected models before ComfyUI starts. The ComfyUI port will return `502` until both finish. Interrupted downloads resume automatically.

Later boots skip completed downloads using a per-model stamp in `/workspace/ComfyUI/models/.presets/`.

## Access

| Port | Service | Notes |
| --- | --- | --- |
| `8188` | ComfyUI | Main UI |
| `8888` | JupyterLab | Starts only if `JUPYTER_PASSWORD` is set; that value is the login token |
| `22` | SSH | Starts only if `PUBLIC_KEY` is set |

Upload source videos and character images with the upload button on the Load Video and Load Image nodes, or through JupyterLab (`/workspace/ComfyUI/input`).

## Adding model sets

Add a new script to the `models/` directory in the source repository, commit, and push. Then restart or deploy with the new `MODEL` value.

Source: https://github.com/patricksheedy/test-runpod
