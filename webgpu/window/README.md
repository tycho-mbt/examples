# webgpu/window

Verifies WebGPU presentation through `laplaceliu/tycho`: a real window from `laplaceliu/tycho_window`
→ `WGPUSurface` (X11 `Window`, Wayland `wl_surface`, Win32 `HWND`, or the macOS `CAMetalLayer`) →
swapchain acquire → render → back-buffer readback → present.

**This example is window-only:** presentation is the thing being verified, so it creates a swapchain
even without `--window` (the same shape as `dx12/present`). Three verification frames are drawn and
read back, then `--window` keeps presenting until the window is closed or Esc is pressed.

The swapchain format is whatever the surface accepts, preferring linear 8-bit: Vulkan/X11 surfaces
commonly report `BGRA8`, Metal `RGBA8`. The pixel check undoes the byte order, so the assertion does
not depend on the platform's choice.

## Run

```bash
python3 tools/build.py
./_build/native/debug/build/laplaceliu/tycho_vulkan_examples/webgpu/window/window.exe
```

Expected (the format depends on the platform):

```
[webgpu/window] OK — presented 3 frames over BGRA8 (800x600, background=(25, 51, 102), center=(73, 73, 109), 0 validation errors)
```

`TYCHO_WGPU_LIB` selects the WebGPU implementation, exactly as in `webgpu/rhi-triangle`. Hosts
without a library, and hosts whose desktop refuses a presentation surface (a session-0 runner),
report `SKIP`.

## Screenshot

![webgpu/window screenshot](./screenshot.png)

> Pass `--window` (or `TYCHO_WINDOW=1`) to keep presenting after the three verification frames.
