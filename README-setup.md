# Runpod Template Setup

## 1. Add the template to Runpod (for me)

1. Push the `gitrepo` folder to the **public** GitHub repository at <https://github.com/patricksheedy/test-runpod>.
2. Open <https://console.runpod.io/user/templates> and click **New Template**.
3. Set:
   - **Name:** `ComfyUI - Model Presets`
   - **Container Image:** `runpod/pytorch:2.2.0-cu1320-torch2150-ubuntu2404`
   - **Container Disk:** `100 GB`
   - **Volume:** `100 GB`
   - **Volume Mount Path:** `/workspace`
   - **HTTP Ports:** `8188`, `8888`
   - **TCP Ports:** `22`
4. Add these **Environment Variables**:
   - `MODEL=minimax`
   - `REPO_URL=https://github.com/patricksheedy/test-runpod.git`
   - `REPO_REF=main`
5. Set **Docker Entrypoint** to:

   ```bash
   /bin/bash -c
   ```

6. Set **Container Start Command** to:

   ```bash
   R=/workspace/comfyui-runpod; REF=${REPO_REF:-main}; if [ -d "$R/.git" ]; then git -C "$R" remote set-url origin "$REPO_URL"; git -C "$R" fetch --depth 1 origin "$REF" && git -C "$R" reset --hard FETCH_HEAD; else rm -rf "$R"; git clone --depth 1 --branch "$REF" "$REPO_URL" "$R"; fi; exec bash "$R/runpod.sh"
   ```

7. Paste the contents of `template-readme.md` into the template README.
8. Click **Save Template**.
9. Make the template **public** if you want other people to find it.

> The image needs a host with a CUDA 13.2 capable driver (580 or newer). RTX 5090 and B200 work with this image.

## 2. Run MiniMax with the template (for users)

1. Find **ComfyUI - Model Presets** in Runpod.
2. Click **Deploy**.
3. Set `MODEL=minimax` in **Environment Variables**.
4. Choose a GPU with **48 GB VRAM or more**.
5. Click **Deploy**.
6. Wait a few minutes for the ComfyUI install, then 10–30 minutes for the ~54 GB model download. Port `8188` shows `502` until both finish.
7. Open port `8188` when ComfyUI is ready.
8. Download the workflow from <https://patricksheedy.com/posts/minimax-h3-character-swap-multiple/> and drag it into ComfyUI.
9. Upload your source video and character images.
10. Click **Run**.
11. Stop or terminate the pod when done.
