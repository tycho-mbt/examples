// rhi/uniform — Cross-backend RHI uniform buffer binding (Vulkan / DX12 / WebGPU-native / WebGPU-JS).
//
// Absorbs the former `webgpu/rhi-uniform`: uploads a vec4 RGBA colour into a
// uniform buffer at binding 0 and verifies the rendered triangle carries that exact colour.

///|
const VERIFY_WIDTH : Int = 800

///|
const VERIFY_HEIGHT : Int = 600

///|
pub async fn run() -> Unit {
  let opts = @exwin.Options::parse("rhi/uniform")
  try {
    let dev = @exwin_rhi.open_device(opts)
    let (vert, frag, vs_entry, fs_entry) = @exwin_rhi.select_shaders(
      dev, spv_vert, spv_frag, wgsl_source, dxil_vert~, dxil_frag~, msl_vert~, msl_frag~,
    )
    let ubo = dev.create_buffer_with(
      16,
      @rhi.BufferKind::Uniform,
      @rhi.MemoryLocation::CpuToGpu,
    )
    ubo.upload_floats([(0.2 : Float), (0.85 : Float), (0.35 : Float), (1.0 : Float)], 0, -1)

    let clear = @rhi.ClearColor::rgba(0.05, 0.08, 0.14, 1.0)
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
        uniform_slots=1,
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
        pass.bind_uniform(pipe, 0, ubo, 0, -1)
        pass.draw(3, 1)
      },
    )
    dev.end_commands(cmd)
    let px = @exwin_rhi.read_texture(rt)
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)

    let bg = @exwin.pixel_rgb(px, VERIFY_WIDTH, 4, 4)
    let center = @exwin.pixel_rgb(px, VERIFY_WIDTH, VERIFY_WIDTH / 2, VERIFY_HEIGHT / 2)
    let mut frames = 1

    if opts.window {
      let sc = @exwin_rhi.open(dev, opts, clear_color=clear)
      let swap_pipe = sc.create_pipeline_desc(
        @rhi.PipelineDesc::graphics(
          vert,
          frag,
          vert_entry=vs_entry,
          frag_entry=fs_entry,
          uniform_slots=1,
          color_targets=[
            @rhi.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      frames = @exwin_rhi.run_window(sc, opts, (_f) => {
        let frame_cmd = sc.begin_frame()
        frame_cmd.bind_pipeline(swap_pipe)
        frame_cmd.bind_uniform(swap_pipe, 0, ubo, 0, -1)
        frame_cmd.draw(3, 1)
        sc.end_frame(frame_cmd)
      })
      swap_pipe.destroy()
      sc.destroy()
    }

    let errs = dev.validation_errors()
    pipe.destroy()
    rt.destroy()
    ubo.destroy()
    dev.destroy()
    let bg_ok = @exwin.close_to(bg, (13, 20, 36), 4)
    let tri_ok = @exwin.close_to(center, (51, 217, 89), 6)
    if bg_ok && tri_ok && errs == 0 {
      println(
        "[rhi/uniform] OK — uniform colour rendered (\{VERIFY_WIDTH}x\{VERIFY_HEIGHT}, bg=\{@exwin.rgb_text(bg)}, center=\{@exwin.rgb_text(center)}, frames=\{frames}, 0 validation errors)",
      )
    } else {
      println(
        "[rhi/uniform] FAIL — bg=\{@exwin.rgb_text(bg)} center=\{@exwin.rgb_text(center)} validation_errors=\{errs}",
      )
    }
  } catch {
    err => println("[rhi/uniform] FAIL — \{err}")
  }
}
