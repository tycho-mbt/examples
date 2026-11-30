# webgpu/2d-vertices

The 2D engine's own `vertices` shader running on the WebGPU backend
(`BackendKind::WebGpu`), driven through the unified `laplaceliu/tycho` (`@tycho`) façade.

`laplaceliu/tycho_2d` ships two artifacts of the same GLSL: SPIR-V for Vulkan and DX12, and WGSL for
WebGPU. The WGSL comes from `tools/gen-wgsl-shaders.py`, which walks the GLSL through
`glslangValidator` (GLSL → SPIR-V) and `naga` (SPIR-V → WGSL), rewriting the two constructs WGSL
cannot spell:

| Vulkan GLSL | WGSL |
|---|---|
| `layout(push_constant) uniform PC { ... }` | `uniform` block at binding `2 * texture_slots` |
| `uniform sampler2D u_tex` | `texture_2d` at binding 0 plus `sampler` at binding 1 |

Those numbers are not arbitrary: they are what `wgpu_backend.mbt` derives for `push_constants_*` and
`bind_texture`, so the shader and the RHI agree by construction rather than by coincidence.

The example positions a textured quad — the left half of the frame — entirely from the push constant
block and samples a 2x2 atlas. The four texels must land in their own quadrants.

## Run

```bash
python3 tools/gen-wgsl-shaders.py    # needs glslangValidator and `cargo install naga-cli`
python3 tools/build.py
./_build/native/debug/build/laplaceliu/tycho_vulkan_examples/webgpu/2d-vertices/2d-vertices.exe
```

Expected:

```
[webgpu/2d-vertices] OK — 2d vertices shader from generated WGSL (800x600, tl=(255, 0, 0) tr=(0, 255, 0) bl=(0, 0, 255) br=(255, 255, 255), 0 validation errors)
```

## Notes

- The generated sources are committed, so building Tycho does not require glslang or naga; only
  regenerating them does.
- The push block is rewritten in place, because GLSL needs the block declared before its first use,
  and the size is checked against the shader rather than assumed: the generator fails when the block
  has any field other than `vec4`.
- Only pipelines whose GLSL uses uniforms, textures and push constants are converted. The rest of the
  2D renderer binds storage buffers, which the WebGPU backend does not accept yet, so `prim2d` and
  friends stay on the Vulkan path until that lands.

## Screenshot

![webgpu/2d-vertices screenshot](./screenshot.png)

> Runs headless by default for automated verification. Pass `--window` (or `TYCHO_WINDOW=1`) to
> render on screen after the checks ran.
