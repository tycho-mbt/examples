# webgpu/rhi-uniform

A uniform buffer through the unified `laplaceliu/tycho` (`@tycho`) façade on the WebGPU backend
(`BackendKind::WebGpu`).

The vertex shader scales the quad by `params.xy`, read from
`@group(0) @binding(0) var<uniform> params : vec4f`. The upload goes through
`RenderPass::bind_uniform`, which the WebGPU backend turns into an immutable `WGPUBindGroup`
created from the pipeline's **automatic** bind group layout — the example never declares a
`WGPUBindGroupLayout` by hand.

The uniform scales the quad to half size, so the checks are unambiguous: a point that was inside the
unscaled quad (`ndc 0.7, 0.7`) must now be background, while a point inside the scaled quad
(`ndc 0.2, 0.2`) must still be covered. That only holds when the uniform reached the shader; a
missing or zeroed uniform collapses the quad and fails both samples.

## Run

```bash
python3 tools/build.py
./_build/native/debug/build/laplaceliu/tycho_vulkan_examples/webgpu/rhi-uniform/rhi-uniform.exe
```

Expected:

```
[webgpu/rhi-uniform] OK — scaled by a uniform buffer (800x600, inside=(63, 0, 192), outside=(25, 51, 102), 0 validation errors)
```

A native WebGPU implementation must be loadable at run time. Without `TYCHO_WGPU_LIB` the loader
looks for `libwgpu_native.so` / `libwgpu_native.dylib` / `wgpu_native.dll`, then the Dawn
equivalents; when none is found the example reports `SKIP`.

## Screenshot

![webgpu/rhi-uniform screenshot](./screenshot.png)

> Runs headless by default for automated verification. Pass `--window` (or `TYCHO_WINDOW=1`) to
> render on screen after the checks ran.
