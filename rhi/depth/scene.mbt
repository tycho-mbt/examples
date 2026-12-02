// rhi/depth — Cross-backend RHI depth attachment and depth testing (Vulkan / DX12 / WebGPU-native / WebGPU-JS).
//
// Absorbs the former `webgpu/rhi-depth`: draws a near red quad (z = 0.25) first,
// then a far green quad (z = 0.75). With Depth32F and CompareOp::Less the
// overlap must remain red.

///|
const VERIFY_WIDTH : Int = 800

///|
const VERIFY_HEIGHT : Int = 600

///|
const CLEAR_R : Int = 25

///|
const CLEAR_G : Int = 51

///|
const CLEAR_B : Int = 102

///|
const VERTEX_STRIDE : Int = 24

///|
const QUAD_VERTS : Int = 6

///|
let depth_vertices : FixedArray[Float] = [
  // Near quad: x in [-1.0, 0.2], y in [-0.6, 0.6], red, z = 0.25.
  (-1.0 : Float), (-0.6 : Float), (0.25 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (0.2 : Float), (-0.6 : Float), (0.25 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (0.2 : Float), (0.6 : Float), (0.25 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (-1.0 : Float), (-0.6 : Float), (0.25 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (0.2 : Float), (0.6 : Float), (0.25 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (-1.0 : Float), (0.6 : Float), (0.25 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  // Far quad: x in [-0.2, 1.0], y in [-0.6, 0.6], green, z = 0.75.
  (-0.2 : Float), (-0.6 : Float), (0.75 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
  (1.0 : Float), (-0.6 : Float), (0.75 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
  (1.0 : Float), (0.6 : Float), (0.75 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
  (-0.2 : Float), (-0.6 : Float), (0.75 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
  (1.0 : Float), (0.6 : Float), (0.75 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
  (-0.2 : Float), (0.6 : Float), (0.75 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
]

///|
fn at_ndc(ndc_x : Float) -> Int {
  ((ndc_x.to_double() * 0.5 + 0.5) * VERIFY_WIDTH.to_double()).to_int()
}

///|
pub async fn run() -> Unit {
  let opts = @exwin.Options::parse("rhi/depth")
  try {
    let dev = @exwin_rhi.open_device(opts)
    let (vert, frag, vs_entry, fs_entry) = @exwin_rhi.select_shaders(
      dev, spv_vert, spv_frag, wgsl_source, dxil_vert~, dxil_frag~, msl_vert~, msl_frag~,
    )
    let vbuf = dev.create_buffer_with(
      depth_vertices.length() * 4,
      @rhi.BufferKind::Vertex,
      @rhi.MemoryLocation::CpuToGpu,
    )
    vbuf.upload_floats(depth_vertices, 0, -1)

    let layouts = [
      @rhi.VertexBufferLayout::new(
        VERTEX_STRIDE,
        [
          @rhi.VertexAttribute::new(0, @rhi.VertexFormat::Float3, 0),
          @rhi.VertexAttribute::new(1, @rhi.VertexFormat::Float3, 12),
        ],
      ),
    ]
    let ds = @rhi.DepthStencilState::new(
      depth_test=true,
      write=true,
      compare=@rhi.CompareOp::Less,
      format=@rhi.TextureFormat::Depth32F,
    )
    let clear = @rhi.ClearColor::rgba(0.1, 0.2, 0.4, 1.0)
    let rt = dev.create_render_target(
      VERIFY_WIDTH,
      VERIFY_HEIGHT,
      @rhi.TextureFormat::RGBA8,
      @rhi.SampleCount::X1,
    )
    let depth = dev.create_depth_texture_format(
      VERIFY_WIDTH,
      VERIFY_HEIGHT,
      @rhi.TextureFormat::Depth32F,
      @rhi.SampleCount::X1,
    )
    let pipe = dev.create_graphics_pipeline(
      @rhi.PipelineDesc::graphics(
        vert,
        frag,
        vert_entry=vs_entry,
        frag_entry=fs_entry,
        vertex_layouts=layouts,
        depth_stencil=ds,
        color_targets=[
          @rhi.ColorTargetState::new(format=@rhi.TextureFormat::RGBA8),
        ],
      ),
    )
    let cmd = dev.begin_commands()
    cmd.render_pass(
      [@rhi.RenderTargetDesc::new(rt.id(), clear_color=clear)],
      depth=@rhi.DepthTargetDesc::new(depth.id(), clear_depth=(1.0 : Float)),
      fn(pass) {
        pass.bind_pipeline(pipe)
        pass.bind_vertex(0, vbuf, 0)
        pass.draw(QUAD_VERTS, 1)
        pass.bind_vertex(0, vbuf, QUAD_VERTS * VERTEX_STRIDE)
        pass.draw(QUAD_VERTS, 1)
      },
    )
    dev.end_commands(cmd)
    let px = @exwin_rhi.read_texture(rt)
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)

    let y = VERIFY_HEIGHT / 2
    let left = @exwin.pixel_rgb(px, VERIFY_WIDTH, at_ndc(-0.6), y)
    let right = @exwin.pixel_rgb(px, VERIFY_WIDTH, at_ndc(0.6), y)
    let overlap = @exwin.pixel_rgb(px, VERIFY_WIDTH, at_ndc(0.0), y)
    let bg = @exwin.pixel_rgb(px, VERIFY_WIDTH, at_ndc(0.0), 20)

    if opts.window {
      let sc = @exwin_rhi.open(
        dev,
        opts,
        depth=true,
        depth_format=@rhi.TextureFormat::Depth32F,
        clear_color=clear,
      )
      let swap_pipe = sc.create_pipeline_desc(
        @rhi.PipelineDesc::graphics(
          vert,
          frag,
          vert_entry=vs_entry,
          frag_entry=fs_entry,
          vertex_layouts=layouts,
          depth_stencil=ds,
          color_targets=[
            @rhi.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      let _ = @exwin_rhi.run_window(sc, opts, (_f) => {
        let frame_cmd = sc.begin_frame()
        frame_cmd.bind_pipeline(swap_pipe)
        frame_cmd.bind_vertex(0, vbuf, 0)
        frame_cmd.draw(QUAD_VERTS, 1)
        frame_cmd.bind_vertex(0, vbuf, QUAD_VERTS * VERTEX_STRIDE)
        frame_cmd.draw(QUAD_VERTS, 1)
        sc.end_frame(frame_cmd)
      })
      swap_pipe.destroy()
      sc.destroy()
    }

    let errs = dev.validation_errors()
    pipe.destroy()
    depth.destroy()
    rt.destroy()
    vbuf.destroy()
    dev.destroy()
    let ok = errs == 0 &&
      @exwin.close_to(left, (255, 0, 0), 4) &&
      @exwin.close_to(right, (0, 255, 0), 4) &&
      @exwin.close_to(overlap, (255, 0, 0), 4) &&
      @exwin.close_to(bg, (CLEAR_R, CLEAR_G, CLEAR_B), 3)
    if ok {
      println(
        "[rhi/depth] OK — depth test rejected far quad (\{VERIFY_WIDTH}x\{VERIFY_HEIGHT}, left=\{@exwin.rgb_text(left)} right=\{@exwin.rgb_text(right)} overlap=\{@exwin.rgb_text(overlap)}, 0 validation errors)",
      )
    } else {
      println(
        "[rhi/depth] FAIL — left=\{@exwin.rgb_text(left)} right=\{@exwin.rgb_text(right)} overlap=\{@exwin.rgb_text(overlap)} bg=\{@exwin.rgb_text(bg)} validation_errors=\{errs}",
      )
    }
  } catch {
    err => println("[rhi/depth] FAIL — \{err}")
  }
}
