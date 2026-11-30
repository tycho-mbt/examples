# webgpu/rhi-msaa

4x multisampling and the resolve target through the unified `laplaceliu/tycho` (`@tycho`) façade on
the WebGPU backend (`BackendKind::WebGpu`).

The same triangle is rendered twice over the same 800x600 viewport: once with `SampleCount::X1` and
once with `SampleCount::X4`. Its hypotenuse is a long diagonal, which is the only thing that
distinguishes the two frames — with four samples per pixel the edge becomes a coverage gradient,
while one sample per pixel can only pick the clear colour or the triangle colour.

`rhi-msaa` counts 800 blended edge pixels at 4x and 0 at 1x, so the check is a measurement rather
than a screenshot diff.

## Run

```bash
python3 tools/build.py
./_build/native/debug/build/laplaceliu/tycho_vulkan_examples/webgpu/rhi-msaa/rhi-msaa.exe
```

Expected:

```
[webgpu/rhi-msaa] OK — 4x resolved 800 blended edge pixels against 0 at 1x (800x600, inside=(255, 153, 51), 0 validation errors)
```

## Notes

- WebGPU cannot map a multisampled texture, so the 4x frame resolves into a single-sample
  `RenderTargetDesc.resolve_texture` and readback goes through that. Reading a multisampled texture
  directly reports `BackendUnsupported` instead of returning garbage.
- A multisampled texture may only carry `RenderAttachment` usage; `create_render_target` already
  drops `copy_src`/`sampled` for `X4`, so the pipeline sample count and the attachment sample count
  are the only things that have to agree.
- Only 1x and 4x are accepted, which is the portable WebGPU subset.

## Screenshot

![webgpu/rhi-msaa screenshot](./screenshot.png)

> Runs headless by default for automated verification. Pass `--window` (or `TYCHO_WINDOW=1`) to
> render on screen after the checks ran.
