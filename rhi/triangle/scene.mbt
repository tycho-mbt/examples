// rhi/triangle — Cross-backend RHI RGB triangle (Vulkan / DX12 / WebGPU-native / WebGPU-JS).
//
// Absorbs the former `webgpu/rhi-triangle`: selects precompiled SPIR-V or WGSL
// via `dev.shader_language()` so the same scene renders pixel-identically on
// native and browser targets.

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
pub async fn run() -> Unit {
  let opts = @exwin.Options::parse("rhi/triangle")
  try {
    let dev = @exwin_rhi.open_device(opts)
    let (vert, frag, vs_entry, fs_entry) = @exwin_rhi.select_shaders(
      dev, spv_vert, spv_frag, wgsl_source, dxil_vert~, dxil_frag~, msl_vert~, msl_frag~,
    )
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
        pass.draw(3, 1)
      },
    )
    dev.end_commands(cmd)
    let px = @exwin_rhi.read_texture(rt)
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)

    let bg = @exwin.pixel_rgb(px, VERIFY_WIDTH, 2, 2)
    let center = @exwin.pixel_rgb(px, VERIFY_WIDTH, VERIFY_WIDTH / 2, VERIFY_HEIGHT / 2)
    let non_zero = @exwin.count_nonzero_rgb(px)
    let mut frames = 1

    if opts.window {
      let sc = @exwin_rhi.open(dev, opts, clear_color=clear)
      let swap_pipe = sc.create_pipeline_desc(
        @rhi.PipelineDesc::graphics(
          vert,
          frag,
          vert_entry=vs_entry,
          frag_entry=fs_entry,
          color_targets=[
            @rhi.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      frames = @exwin_rhi.run_window(sc, opts, (_f) => {
        let frame_cmd = sc.begin_frame()
        frame_cmd.bind_pipeline(swap_pipe)
        frame_cmd.draw(3, 1)
        sc.end_frame(frame_cmd)
      })
      swap_pipe.destroy()
      sc.destroy()
    }

    let errs = dev.validation_errors()
    pipe.destroy()
    rt.destroy()
    dev.destroy()
    let bg_ok = @exwin.close_to(bg, (CLEAR_R, CLEAR_G, CLEAR_B), 3)
    let tri_ok = !@exwin.close_to(center, (CLEAR_R, CLEAR_G, CLEAR_B), 6)
    if bg_ok && tri_ok && non_zero > 0 && errs == 0 {
      println(
        "[rhi/triangle] OK — RGB triangle rendered (\{VERIFY_WIDTH}x\{VERIFY_HEIGHT}, bg=\{@exwin.rgb_text(bg)}, center=\{@exwin.rgb_text(center)}, frames=\{frames}, 0 validation errors)",
      )
    } else {
      println(
        "[rhi/triangle] FAIL — bg=\{@exwin.rgb_text(bg)} center=\{@exwin.rgb_text(center)} validation_errors=\{errs}",
      )
    }
  } catch {
    err => println("[rhi/triangle] FAIL — \{err}")
  }
}
