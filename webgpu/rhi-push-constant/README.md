# webgpu/rhi-push-constant

Push constants through the unified `laplaceliu/tycho` (`@tycho`) façade on the WebGPU backend
(`BackendKind::WebGpu`).

Standard WebGPU has no push constants. The backend stands them in with a small uniform buffer bound
at the highest binding of group 0 that no declared uniform or texture slot already occupies — for a
pipeline with no uniform or texture slots, that is `@binding(0)`. The example declares exactly that
and drives the block from `RenderPass::push_constants_floats`.

The same quad is drawn twice: once with an offset of `(-0.5, -0.5)` and once with `(0.5, 0.5)`, both
scaled to `0.3`. The lower-left and upper-right samples must be covered while the other two corners
stay at the clear colour, which only holds when each push constant block reaches its own draw. A
leaked or ignored block would cover both corners, or none.

## Run

```bash
python3 tools/build.py
./_build/native/debug/build/laplaceliu/tycho_vulkan_examples/webgpu/rhi-push-constant/rhi-push-constant.exe
```

Expected:

```
[webgpu/rhi-push-constant] OK — two draws from two push constant blocks (800x600, ll=(127, 1, 127) ur=(127, 1, 127), 0 validation errors)
```

A native WebGPU implementation must be loadable at run time. Without `TYCHO_WGPU_LIB` the loader
looks for `libwgpu_native.so` / `libwgpu_native.dylib` / `wgpu_native.dll`, then the Dawn
equivalents; when none is found the example reports `SKIP`.

## Notes

- A block is capped at 256 bytes (the RHI's usual push constant budget); a larger one is rejected
  with `InvalidArgument` at pipeline creation.
- Each `push_constants_*` call allocates a small uniform buffer that is released with the
  submission. A dynamic-offset ring would be cheaper per draw but needs an explicit
  `WGPUBindGroupLayout`, while this keeps the pipeline's automatic layout; the ring is a follow-up
  optimisation, not an API change.

## Screenshot

![webgpu/rhi-push-constant screenshot](./screenshot.png)

> Runs headless by default for automated verification. Pass `--window` (or `TYCHO_WINDOW=1`) to
> render on screen after the checks ran.
