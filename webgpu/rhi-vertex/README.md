# webgpu/rhi-vertex

Vertex and index buffers through the unified `laplaceliu/tycho` (`@tycho`) façade on the WebGPU
backend (`BackendKind::WebGpu`).

The example proves the buffer path end to end:

- a `BufferKind::Vertex` buffer uploaded with `Buffer::upload_floats` (interleaved `vec2f` position
  at offset 0 and `vec3f` colour at offset 8, stride 20),
- a `BufferUsage::index()` buffer uploaded with `Buffer::upload_uint32`,
- a pipeline that declares the interleaved vertex layout
  (`PipelineDesc::graphics(vertex_layouts=...)`),
- a frame drawn with `bind_vertex` + `bind_index` + `draw_indexed`.

The quad is split along the `v0`–`v2` diagonal, so the lower-left half of the verified frame leans
red (vertex 0) and the upper-right half leans blue (vertex 2); the corners stay at the clear colour.

## Run

```bash
python3 tools/build.py
./_build/native/debug/build/laplaceliu/tycho_vulkan_examples/webgpu/rhi-vertex/rhi-vertex.exe
```

Expected:

```
[webgpu/rhi-vertex] OK — indexed quad from vertex/index buffers (800x600, left=(191, 0, 63), right=(64, 0, 191), 0 validation errors)
```

A native WebGPU implementation must be loadable at run time. Without `TYCHO_WGPU_LIB` the loader
looks for `libwgpu_native.so` / `libwgpu_native.dylib` / `wgpu_native.dll`, then the Dawn
equivalents; when none is found the example reports `SKIP`, so hosts without an implementation stay
green.

## Screenshot

![webgpu/rhi-vertex screenshot](./screenshot.png)

> Runs headless by default for automated verification. Pass `--window` (or `TYCHO_WINDOW=1`) to
> render on screen after the checks ran.
