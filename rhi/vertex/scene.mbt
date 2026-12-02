// rhi/vertex — Cross-backend RHI vertex + index buffers (Vulkan / DX12 / WebGPU-native / WebGPU-JS).
//
// Absorbs the former `webgpu/rhi-vertex`: uploads an interleaved (vec2 pos,
// vec3 color) vertex buffer and Uint16 index buffer and draws a coloured quad.

///|
const VERIFY_WIDTH : Int = 800

///|
const VERIFY_HEIGHT : Int = 600

///|
const VERTEX_STRIDE : Int = 20

///|
let quad_vertices : FixedArray[Float] = [
  (-0.6 : Float), (-0.6 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (0.6 : Float), (-0.6 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
  (0.6 : Float), (0.6 : Float), (0.0 : Float), (0.0 : Float), (1.0 : Float),
  (-0.6 : Float), (0.6 : Float), (1.0 : Float), (1.0 : Float), (0.0 : Float),
]

///|
let quad_indices : FixedArray[UInt16] = [
  (0 : UInt16), (1 : UInt16), (2 : UInt16),
  (0 : UInt16), (2 : UInt16), (3 : UInt16),
]

///|
pub async fn run() -> Unit {
  let opts = @exwin.Options::parse("rhi/vertex")
  try {
    let dev = @exwin_rhi.open_device(opts)
    let (vert, frag, vs_entry, fs_entry) = @exwin_rhi.select_shaders(
      dev, spv_vert, spv_frag, wgsl_source, dxil_vert~, dxil_frag~, msl_vert~, msl_frag~,
    )
    let vbuf = dev.create_buffer_with(
      quad_vertices.length() * 4,
      @rhi.BufferKind::Vertex,
      @rhi.MemoryLocation::CpuToGpu,
    )
    vbuf.upload_floats(quad_vertices, 0, -1)
    let ibuf = dev.create_buffer_with(
      quad_indices.length() * 2,
      @rhi.BufferKind::Index,
      @rhi.MemoryLocation::CpuToGpu,
    )
    ibuf.upload_uint16(quad_indices, 0, -1)

    let layouts = [
      @rhi.VertexBufferLayout::new(
        VERTEX_STRIDE,
        [
          @rhi.VertexAttribute::new(0, @rhi.VertexFormat::Float2, 0),
          @rhi.VertexAttribute::new(1, @rhi.VertexFormat::Float3, 8),
        ],
      ),
    ]
    let clear = @rhi.ClearColor::rgba(0.1, 0.12, 0.2, 1.0)
    let rt = dev.create_render_target(
      VERIFY_WIDTH,
      VERIFY_HEIGHT,
      @rhi.TextureFormat::RGBA8,
      @rhi.SampleCount::X1,
    )
    let pipe = dev.create_graphics_pipeline(
      @rhi.PipelineDesc::graphics(
        vert,
        frag,
        vert_entry=vs_entry,
        frag_entry=fs_entry,
        vertex_layouts=layouts,
        color_targets=[
          @rhi.ColorTargetState::new(format=@rhi.TextureFormat::RGBA8),
        ],
      ),
    )
    let cmd = dev.begin_commands()
    cmd.render_pass(
      [@rhi.RenderTargetDesc::new(rt.id(), clear_color=clear)],
      fn(pass) {
        pass.bind_pipeline(pipe)
        pass.bind_vertex(0, vbuf, 0)
        pass.bind_index(ibuf, @rhi.IndexType::Uint16, 0)
        pass.draw_indexed(6, 1)
      },
    )
    dev.end_commands(cmd)
    let px = @exwin_rhi.read_texture(rt)
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)

    let bg = @exwin.pixel_rgb(px, VERIFY_WIDTH, 4, 4)
    let center = @exwin.pixel_rgb(px, VERIFY_WIDTH, VERIFY_WIDTH / 2, VERIFY_HEIGHT / 2)
    let tl = @exwin.pixel_rgb(px, VERIFY_WIDTH, 200, 150)
    let mut frames = 1

    if opts.window {
      let sc = @exwin_rhi.open(dev, opts, clear_color=clear)
      let swap_pipe = sc.create_pipeline_desc(
        @rhi.PipelineDesc::graphics(
          vert,
          frag,
          vert_entry=vs_entry,
          frag_entry=fs_entry,
          vertex_layouts=layouts,
          color_targets=[
            @rhi.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      frames = @exwin_rhi.run_window(sc, opts, (_f) => {
        let frame_cmd = sc.begin_frame()
        frame_cmd.bind_pipeline(swap_pipe)
        frame_cmd.bind_vertex(0, vbuf, 0)
        frame_cmd.bind_index(ibuf, @rhi.IndexType::Uint16, 0)
        frame_cmd.draw_indexed(6, 1)
        sc.end_frame(frame_cmd)
      })
      swap_pipe.destroy()
      sc.destroy()
    }

    let errs = dev.validation_errors()
    pipe.destroy()
    rt.destroy()
    ibuf.destroy()
    vbuf.destroy()
    dev.destroy()
    let bg_ok = @exwin.close_to(bg, (25, 31, 51), 4)
    let quad_ok = !@exwin.close_to(center, bg, 10) && tl.0 > 150
    if bg_ok && quad_ok && errs == 0 {
      println(
        "[rhi/vertex] OK — indexed quad rendered (\{VERIFY_WIDTH}x\{VERIFY_HEIGHT}, bg=\{@exwin.rgb_text(bg)}, tl=\{@exwin.rgb_text(tl)}, center=\{@exwin.rgb_text(center)}, frames=\{frames}, 0 validation errors)",
      )
    } else {
      println(
        "[rhi/vertex] FAIL — bg=\{@exwin.rgb_text(bg)} tl=\{@exwin.rgb_text(tl)} center=\{@exwin.rgb_text(center)} validation_errors=\{errs}",
      )
    }
  } catch {
    err => println("[rhi/vertex] FAIL — \{err}")
  }
}
