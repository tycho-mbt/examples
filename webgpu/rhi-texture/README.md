# webgpu/rhi-texture

Sampled textures through the unified `laplaceliu/tycho` (`@tycho`) façade on the WebGPU backend
(`BackendKind::WebGpu`).

A 2x2 RGBA8 texture (red, green / blue, white) is uploaded with
`Device::create_texture_desc(..., data=...)`, bound with `RenderPass::bind_texture`, and stretched
over a full-viewport quad with a nearest/clamp sampler.

WGSL keeps textures and samplers in **separate** bindings, unlike Vulkan's combined image samplers.
The RHI still pairs them per texture slot, so the backend maps slot `k` to
`texture_bindings[k]` for the texture and `texture_bindings[k] + texture_slots` for its sampler. The
example's shader uses `@binding(0)` for the texture and `@binding(1)` for the sampler, which is what
that rule produces for one slot.

## Run

```bash
python3 tools/build.py
./_build/native/debug/build/laplaceliu/tycho_vulkan_examples/webgpu/rhi-texture/rhi-texture.exe
```

Expected:

```
[webgpu/rhi-texture] OK — sampled a 2x2 texture over the viewport (800x600, tl=(255, 0, 0) tr=(0, 255, 0) bl=(0, 0, 255) br=(255, 255, 255), 0 validation errors)
```

Each quadrant of the frame samples one texel, so the check covers the upload, the sampler and the
binding numbers in one assertion. A missing or misnumbered sampler binding fails the group creation
instead of silently sampling garbage.

A native WebGPU implementation must be loadable at run time. Without `TYCHO_WGPU_LIB` the loader
looks for `libwgpu_native.so` / `libwgpu_native.dylib` / `wgpu_native.dll`, then the Dawn
equivalents; when none is found the example reports `SKIP`.

## Screenshot

![webgpu/rhi-texture screenshot](./screenshot.png)

> Runs headless by default for automated verification. Pass `--window` (or `TYCHO_WINDOW=1`) to
> render on screen after the checks ran.
