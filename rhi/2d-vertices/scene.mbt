// rhi/2d-vertices — Cross-backend verification of tycho_2d's own vertices shader
// (SPIR-V on Vulkan/DX12, generated WGSL on WebGPU-native/WebGPU-JS).
//
// Absorbs the former `webgpu/2d-vertices`: draws a textured quad covering the
// left half of the 800x600 frame positioned by the 2D push-constant block.

///|
const VERIFY_WIDTH : Int = 800

///|
const VERIFY_HEIGHT : Int = 600

///|
let clear_rgb : (Int, Int, Int) = (25, 51, 102)

///|
const VERTEX_STRIDE : Int = 32

///|
let quad_vertices : FixedArray[Float] = [
  (0.0 : Float), (0.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float),
  (0.0 : Float), (0.0 : Float),
  (400.0 : Float), (0.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float),
  (1.0 : Float), (0.0 : Float),
  (400.0 : Float), (600.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float),
  (1.0 : Float), (1.0 : Float),
  (0.0 : Float), (0.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float),
  (0.0 : Float), (0.0 : Float),
  (400.0 : Float), (600.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float),
  (1.0 : Float), (1.0 : Float),
  (0.0 : Float), (600.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float),
  (0.0 : Float), (1.0 : Float),
]

///|
let texels : Bytes = b"\xFF\x00\x00\xFF\x00\xFF\x00\xFF\x00\x00\xFF\xFF\xFF\xFF\xFF\xFF"

///|
pub async fn run() -> Unit {
  let opts = @exwin.Options::parse("rhi/2d-vertices")
  try {
    let dev = @exwin_rhi.open_device(opts)
    let (vert, frag, vs_entry, fs_entry) = @exwin_rhi.select_shaders_split(
      dev,
      spv_vert,
      spv_frag,
      @t2d.wgsl_vertices_vert,
      @t2d.wgsl_vertices_frag,
      dxil_vert~,
      dxil_frag~,
      msl_vert~,
      msl_frag~,
    )
    let vertex_buffer = dev.create_buffer_with(
      quad_vertices.length() * 4,
      @rhi.BufferKind::Vertex,
      @rhi.MemoryLocation::CpuToGpu,
    )
    vertex_buffer.upload_floats(quad_vertices, 0, -1)
    let texture = dev.create_texture_desc(
      @rhi.TextureDesc::new(
        2,
        2,
        @rhi.TextureFormat::RGBA8,
        usage=@rhi.TextureUsage::sampled().combine(@rhi.TextureUsage::copy_dst()),
      ),
      texels,
    )
    let sampler = dev.create_sampler_desc(
      @rhi.SamplerDesc::new(
        mag=@rhi.Filter::Nearest,
        min=@rhi.Filter::Nearest,
        mipmap=@rhi.Filter::Nearest,
        address=@rhi.AddressMode::ClampToEdge,
      ),
    )
    let layouts = [
      @rhi.VertexBufferLayout::new(
        VERTEX_STRIDE,
        [
          @rhi.VertexAttribute::new(0, @rhi.VertexFormat::Float2, 0),
          @rhi.VertexAttribute::new(1, @rhi.VertexFormat::Float4, 8),
          @rhi.VertexAttribute::new(2, @rhi.VertexFormat::Float2, 24),
        ],
      ),
    ]
    let clear = @rhi.ClearColor::rgba(0.1, 0.2, 0.4, 1.0)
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
        texture_slots=@t2d.wgsl_vertices_texture_slots,
        push_constant_size=@t2d.wgsl_vertices_push_bytes,
        color_targets=[
          @rhi.ColorTargetState::new(format=@rhi.TextureFormat::RGBA8),
        ],
      ),
    )
    // (width, height, 1/width, 1/height) | uv_rect | flags (x = use_texture) | pad
    let push : FixedArray[Float] = [
      (800.0 : Float), (600.0 : Float), (0.00125 : Float), (0.0016666667 : Float),
      (0.0 : Float), (0.0 : Float), (1.0 : Float), (1.0 : Float),
      (1.0 : Float), (0.0 : Float), (0.0 : Float), (0.0 : Float),
      (0.0 : Float), (0.0 : Float), (0.0 : Float), (0.0 : Float),
    ]
    let cmd = dev.begin_commands()
    cmd.render_pass(
      [@rhi.RenderTargetDesc::new(rt.id(), clear_color=clear)],
      fn(pass) {
        pass.bind_pipeline(pipe)
        pass.bind_vertex(0, vertex_buffer, 0)
        pass.bind_texture(pipe, 0, texture, sampler)
        pass.push_constants_floats(pipe, push, 0)
        pass.draw(6, 1)
      },
    )
    dev.end_commands(cmd)
    let px = @exwin_rhi.read_texture(rt)
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)

    let tl = @exwin.pixel_rgb(px, VERIFY_WIDTH, 100, 150)
    let tr = @exwin.pixel_rgb(px, VERIFY_WIDTH, 300, 150)
    let bl = @exwin.pixel_rgb(px, VERIFY_WIDTH, 100, 450)
    let br = @exwin.pixel_rgb(px, VERIFY_WIDTH, 300, 450)
    let bg = @exwin.pixel_rgb(px, VERIFY_WIDTH, 600, 300)

    if opts.window {
      let sc = @exwin_rhi.open(dev, opts, clear_color=clear)
      let swap_pipe = sc.create_pipeline_desc(
        @rhi.PipelineDesc::graphics(
          vert,
          frag,
          vert_entry=vs_entry,
          frag_entry=fs_entry,
          vertex_layouts=layouts,
          texture_slots=@t2d.wgsl_vertices_texture_slots,
          push_constant_size=@t2d.wgsl_vertices_push_bytes,
          color_targets=[
            @rhi.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      let _ = @exwin_rhi.run_window(sc, opts, (_f) => {
        let frame_cmd = sc.begin_frame()
        frame_cmd.bind_pipeline(swap_pipe)
        frame_cmd.bind_vertex(0, vertex_buffer, 0)
        frame_cmd.bind_texture(swap_pipe, 0, texture, sampler)
        frame_cmd.push_constants_floats(swap_pipe, push, 0)
        frame_cmd.draw(6, 1)
        sc.end_frame(frame_cmd)
      })
      swap_pipe.destroy()
      sc.destroy()
    }

    let errs = dev.validation_errors()
    pipe.destroy()
    rt.destroy()
    sampler.destroy()
    texture.destroy()
    vertex_buffer.destroy()
    dev.destroy()
    let ok = errs == 0 &&
      @exwin.close_to(tl, (255, 0, 0), 4) &&
      @exwin.close_to(tr, (0, 255, 0), 4) &&
      @exwin.close_to(bl, (0, 0, 255), 4) &&
      @exwin.close_to(br, (255, 255, 255), 4) &&
      @exwin.close_to(bg, clear_rgb, 4)
    if ok {
      println(
        "[rhi/2d-vertices] OK — 2d vertices shader verified (\{VERIFY_WIDTH}x\{VERIFY_HEIGHT}, tl=\{@exwin.rgb_text(tl)} tr=\{@exwin.rgb_text(tr)} bl=\{@exwin.rgb_text(bl)} br=\{@exwin.rgb_text(br)}, 0 validation errors)",
      )
    } else {
      println(
        "[rhi/2d-vertices] FAIL — tl=\{@exwin.rgb_text(tl)} tr=\{@exwin.rgb_text(tr)} bl=\{@exwin.rgb_text(bl)} br=\{@exwin.rgb_text(br)} bg=\{@exwin.rgb_text(bg)} validation_errors=\{errs}",
      )
    }
  } catch {
    err => println("[rhi/2d-vertices] FAIL — \{err}")
  }
}
