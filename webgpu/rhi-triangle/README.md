# webgpu/rhi-triangle

Basic triangle rendered through the unified `laplaceliu/tycho` (`@tycho`) façade on the WebGPU
backend (`BackendKind::WebGpu`).

The shader artifact is WGSL, packed into the same `FixedArray[UInt32]` channel the Vulkan path fills
with SPIR-V and the DX12 path with DXIL (`@tycho.wgsl_words`), so `PipelineDesc` stays backend
neutral. The pipeline uses WebGPU's automatic bind group layout and draws from
`@builtin(vertex_index)`: vertex buffers and uniforms belong to the buffer/bind-group milestone.

## Run

```bash
python3 tools/build.py
./_build/native/debug/build/laplaceliu/tycho_vulkan_examples/webgpu/rhi-triangle/rhi-triangle.exe
```

Expected:

```
[webgpu/rhi-triangle] OK — WGSL triangle over the RHI façade (800x600, background=(25, 51, 102), center=(73, 73, 109), 0 validation errors)
```

A native WebGPU implementation must be loadable at run time. Without `TYCHO_WGPU_LIB` the loader
looks for `libwgpu_native.so` / `libwgpu_native.dylib` / `wgpu_native.dll`, then the Dawn
equivalents; when none is found the example reports `SKIP` instead of failing, so hosts without an
implementation stay green:

```bash
TYCHO_WGPU_LIB=/path/to/libwgpu_native.so \
  ./_build/native/debug/build/laplaceliu/tycho_vulkan_examples/webgpu/rhi-triangle/rhi-triangle.exe
```

## Screenshot

![webgpu/rhi-triangle screenshot](./screenshot.png)

> Runs headless by default for automated verification. Pass `--window` (or `TYCHO_WINDOW=1`) to
> render on screen after the checks ran.
