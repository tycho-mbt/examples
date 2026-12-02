// rhi/3d-cube — Cross-backend rotating 3D cube with depth testing, back-face
// culling, index buffer, and 64-byte mat4 push constants.

///|
const VERIFY_WIDTH : Int = 800

///|
const VERIFY_HEIGHT : Int = 600

///|
fn make_mvp(dev : @rhi.Device, angle : Float, aspect : Float) -> @tmath.Mat4 {
  let clip = match dev.shader_language() {
    @rhi.ShaderLanguage::Wgsl => @tmath.ClipSpace::ZeroToOne
    _ => @tmath.ClipSpace::Vulkan
  }
  let proj = @tmath.perspective_rh(
    @tmath.deg_to_rad(60.0),
    aspect,
    0.1,
    10.0,
    clip~,
  )
  let view = @tmath.Mat4::from_translation(@tmath.Vec3::new(0.0, 0.0, -2.2))
  let model = @tmath.Mat4::from_rotation_y(angle) *
    @tmath.Mat4::from_rotation_x(angle * 0.6)
  proj * view * model
}

///|
let cube_verts : FixedArray[Float] = [
  // +Z front face (Red)
  -0.5, -0.5, 0.5, 1.0, 0.1, 0.1,
  0.5, -0.5, 0.5, 1.0, 0.1, 0.1,
  0.5, 0.5, 0.5, 1.0, 0.1, 0.1,
  -0.5, 0.5, 0.5, 1.0, 0.1, 0.1,
  // -Z back face (Blue)
  0.5, -0.5, -0.5, 0.1, 0.1, 1.0,
  -0.5, -0.5, -0.5, 0.1, 0.1, 1.0,
  -0.5, 0.5, -0.5, 0.1, 0.1, 1.0,
  0.5, 0.5, -0.5, 0.1, 0.1, 1.0,
  // +X right face (Green)
  0.5, -0.5, 0.5, 0.1, 0.9, 0.2,
  0.5, -0.5, -0.5, 0.1, 0.9, 0.2,
  0.5, 0.5, -0.5, 0.1, 0.9, 0.2,
  0.5, 0.5, 0.5, 0.1, 0.9, 0.2,
  // -X left face (Yellow)
  -0.5, -0.5, -0.5, 0.9, 0.9, 0.1,
  -0.5, -0.5, 0.5, 0.9, 0.9, 0.1,
  -0.5, 0.5, 0.5, 0.9, 0.9, 0.1,
  -0.5, 0.5, -0.5, 0.9, 0.9, 0.1,
  // +Y top face (Cyan)
  -0.5, 0.5, 0.5, 0.1, 0.9, 0.9,
  0.5, 0.5, 0.5, 0.1, 0.9, 0.9,
  0.5, 0.5, -0.5, 0.1, 0.9, 0.9,
  -0.5, 0.5, -0.5, 0.1, 0.9, 0.9,
  // -Y bottom face (Magenta)
  -0.5, -0.5, -0.5, 0.9, 0.1, 0.9,
  0.5, -0.5, -0.5, 0.9, 0.1, 0.9,
  0.5, -0.5, 0.5, 0.9, 0.1, 0.9,
  -0.5, -0.5, 0.5, 0.9, 0.1, 0.9,
]

///|
let cube_indices : FixedArray[UInt16] = [
  0, 1, 2, 0, 2, 3,
  4, 5, 6, 4, 6, 7,
  8, 9, 10, 8, 10, 11,
  12, 13, 14, 12, 14, 15,
  16, 17, 18, 16, 18, 19,
  20, 21, 22, 20, 22, 23,
]

///|
pub async fn run() -> Unit {
  let opts = @exwin.Options::parse("rhi/3d-cube")
  try {
    let dev = @exwin_rhi.open_device(opts)
    let (vert, frag, vs_entry, fs_entry) = @exwin_rhi.select_shaders(
      dev, spv_vert, spv_frag, wgsl_source, dxil_vert~, dxil_frag~, msl_vert~, msl_frag~,
    )
    let vbuf = dev.create_buffer_with(
      cube_verts.length() * 4,
      @rhi.BufferKind::Vertex,
      @rhi.MemoryLocation::CpuToGpu,
    )
    vbuf.upload_floats(cube_verts, 0, -1)
    let ibuf = dev.create_buffer_with(
      cube_indices.length() * 2,
      @rhi.BufferKind::Index,
      @rhi.MemoryLocation::CpuToGpu,
    )
    ibuf.upload_uint16(cube_indices, 0, -1)

    let layouts = [
      @rhi.VertexBufferLayout::new(
        24,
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
    let clear = @rhi.ClearColor::rgba(0.08, 0.08, 0.12, 1.0)
    let rt = dev.create_render_target(
      VERIFY_WIDTH,
      VERIFY_HEIGHT,
      @rhi.TextureFormat::RGBA8,
      @rhi.SampleCount::X1,
    )
    let depth_rt = dev.create_depth_texture_format(
      VERIFY_WIDTH,
      VERIFY_HEIGHT,
      @rhi.TextureFormat::Depth32F,
      @rhi.SampleCount::X1,
    )
    let raster = @rhi.RasterState::new(
      cull_mode=@rhi.CullMode::Back,
      front_face=@rhi.FrontFace::CounterClockwise,
    )
    let pipe = dev.create_graphics_pipeline(
      @rhi.PipelineDesc::graphics(
        vert,
        frag,
        vert_entry=vs_entry,
        frag_entry=fs_entry,
        vertex_layouts=layouts,
        push_constant_size=64,
        depth_stencil=ds,
        raster~,
        color_targets=[
          @rhi.ColorTargetState::new(format=@rhi.TextureFormat::RGBA8),
        ],
      ),
    )

    // Frame 0 (angle=0 -> red front face at centre) for pixel verification.
    let aspect = Float::from_int(VERIFY_WIDTH) / Float::from_int(VERIFY_HEIGHT)
    let mvp0 = make_mvp(dev, (0.0 : Float), aspect)
    let cmd0 = dev.begin_commands()
    cmd0.render_pass(
      [@rhi.RenderTargetDesc::new(rt.id(), clear_color=clear)],
      depth=@rhi.DepthTargetDesc::new(depth_rt.id()),
      fn(pass) {
        pass.bind_pipeline(pipe)
        pass.push_constants_mat4(pipe, mvp0)
        pass.bind_vertex(0, vbuf, 0)
        pass.bind_index(ibuf, @rhi.IndexType::Uint16, 0)
        pass.draw_indexed(36, 1)
      },
    )
    dev.end_commands(cmd0)
    let px0 = @exwin_rhi.read_texture(rt)

    // Hero frame (angle=0.55) for screenshot export so 3 coloured faces are visible.
    if opts.screenshot != "" {
      let mvp_s = make_mvp(dev, (0.55 : Float), aspect)
      let cmd_s = dev.begin_commands()
      cmd_s.render_pass(
        [@rhi.RenderTargetDesc::new(rt.id(), clear_color=clear)],
        depth=@rhi.DepthTargetDesc::new(depth_rt.id()),
        fn(pass) {
          pass.bind_pipeline(pipe)
          pass.push_constants_mat4(pipe, mvp_s)
          pass.bind_vertex(0, vbuf, 0)
          pass.bind_index(ibuf, @rhi.IndexType::Uint16, 0)
          pass.draw_indexed(36, 1)
        },
      )
      dev.end_commands(cmd_s)
      let px_s = @exwin_rhi.read_texture(rt)
      opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px_s)
    }

    let mut frames = 1
    if opts.window {
      let sc = @exwin_rhi.open(dev, opts, depth=true, clear_color=clear)
      let swap_pipe = sc.create_pipeline_desc(
        @rhi.PipelineDesc::graphics(
          vert,
          frag,
          vert_entry=vs_entry,
          frag_entry=fs_entry,
          vertex_layouts=layouts,
          push_constant_size=64,
          depth_stencil=ds,
          raster~,
          color_targets=[
            @rhi.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      frames = @exwin_rhi.run_window(sc, opts, (f) => {
        let angle = Float::from_int(f) * (0.03 : Float)
        let sc_aspect = Float::from_int(sc.width()) / Float::from_int(sc.height())
        let mvp = make_mvp(dev, angle, sc_aspect)
        let cmd = sc.begin_frame()
        cmd.bind_pipeline(swap_pipe)
        cmd.push_constants_mat4(swap_pipe, mvp, 0)
        cmd.bind_vertex(0, vbuf, 0)
        cmd.bind_index(ibuf, @rhi.IndexType::Uint16, 0)
        cmd.draw_indexed(36, 1)
        sc.end_frame(cmd)
      })
      swap_pipe.destroy()
      sc.destroy()
    }

    let center = @exwin.pixel_rgb(px0, VERIFY_WIDTH, VERIFY_WIDTH / 2, VERIFY_HEIGHT / 2)
    let corner = @exwin.pixel_rgb(px0, VERIFY_WIDTH, 10, 10)
    let errs = dev.validation_errors()
    pipe.destroy()
    depth_rt.destroy()
    rt.destroy()
    ibuf.destroy()
    vbuf.destroy()
    dev.destroy()
    let front_red = center.0 > 200 && center.1 < 60 && center.2 < 60
    let bg_dark = corner.0 < 40 && corner.1 < 40 && corner.2 < 50
    if front_red && bg_dark && errs == 0 {
      println(
        "[rhi/3d-cube] OK — 3D cube rendered (center=\{@exwin.rgb_text(center)}, bg=\{@exwin.rgb_text(corner)}, frames=\{frames}, 0 validation errors)",
      )
    } else {
      println(
        "[rhi/3d-cube] FAIL — center=\{@exwin.rgb_text(center)} corner=\{@exwin.rgb_text(corner)} validation_errors=\{errs}",
      )
    }
  } catch {
    err => println("[rhi/3d-cube] FAIL — \{err}")
  }
}
