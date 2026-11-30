# webgpu/rhi-depth

A depth attachment and the depth test through the unified `laplaceliu/tycho` (`@tycho`) façade on
the WebGPU backend (`BackendKind::WebGpu`).

Two quads overlap in the middle. The near one (`z = 0.25`, red) is drawn first, the far one
(`z = 0.75`, green) second, and the pass carries a `Depth32F` attachment cleared to `1.0`. With
`depth_write` and `compare = Less` the far quad's fragments inside the overlap fail the test, so the
overlap stays red. Draw order alone would have turned it green, which is what makes the centre
sample a real check of the depth path rather than a painter's-algorithm accident.

## Run

```bash
python3 tools/build.py
./_build/native/debug/build/laplaceliu/tycho_vulkan_examples/webgpu/rhi-depth/rhi-depth.exe
```

Expected:

```
[webgpu/rhi-depth] OK — depth test rejected the far quad (800x600, left=(255, 0, 0) right=(0, 255, 0) overlap=(255, 0, 0), 0 validation errors)
```

Samples: `left` and `right` prove each quad rasterises, `overlap` proves the far quad was rejected,
and a sample near the top edge proves the colour attachment was cleared.

A native WebGPU implementation must be loadable at run time. Without `TYCHO_WGPU_LIB` the loader
looks for `libwgpu_native.so` / `libwgpu_native.dylib` / `wgpu_native.dll`, then the Dawn
equivalents; when none is found the example reports `SKIP`.

## Notes

- `Depth32F` and `Depth24Stencil8` both allocate; `Depth24Stencil8` binds with stencil ops that pass
  and keep, so depth-only use works, but an explicit `StencilState` is still rejected with
  `BackendUnsupported`.
- A pipeline with `depth_only` drops its fragment stage, which is how WebGPU spells "write depth and
  no colour" — the substrate for shadow passes.
- The swapchain creates its depth texture on demand and recreates it when the window size changes, so
  `--window` runs the same pipeline with the same depth compare.

## Screenshot

![webgpu/rhi-depth screenshot](./screenshot.png)

> Runs headless by default for automated verification. Pass `--window` (or `TYCHO_WINDOW=1`) to
> render on screen after the checks ran.
