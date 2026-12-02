// rhi/sampler — Cross-backend RHI sampler state: nearest vs linear on a 2x2 checker.

///|
const VERIFY_WIDTH : Int = 800

///|
const VERIFY_HEIGHT : Int = 600

///|
fn centre_green(pixels : FixedArray[Byte]) -> Int {
  pixels[(300 * VERIFY_WIDTH + 400) * 4 + 1].to_int()
}

///|
pub async fn run() -> Unit {
  let opts = @exwin.Options::parse("rhi/sampler")
  try {
    let dev = @exwin_rhi.open_device(opts)
    let (vert, frag, vs_entry, fs_entry) = @exwin_rhi.select_shaders(
      dev, spv_vert, spv_frag, wgsl_source, dxil_vert~, dxil_frag~, msl_vert~, msl_frag~,
    )
    let checker : Bytes = Bytes::from_array([
      0, 0, 0, 255, 255, 255, 255, 255,
      255, 255, 255, 255, 0, 0, 0, 255,
    ])
    let tex = dev.create_texture_desc(
      @rhi.TextureDesc::new(
        2,
        2,
        @rhi.TextureFormat::RGBA8,
        usage=@rhi.TextureUsage::sampled().combine(@rhi.TextureUsage::copy_dst()),
      ),
      checker,
    )
    let nearest = dev.create_sampler_desc(
      @rhi.SamplerDesc::new(
        mag=@rhi.Filter::Nearest,
        min=@rhi.Filter::Nearest,
        mipmap=@rhi.Filter::Nearest,
        address=@rhi.AddressMode::ClampToEdge,
      ),
    )
    let linear = dev.create_sampler_desc(
      @rhi.SamplerDesc::new(
        mag=@rhi.Filter::Linear,
        min=@rhi.Filter::Linear,
        mipmap=@rhi.Filter::Linear,
        address=@rhi.AddressMode::ClampToEdge,
      ),
    )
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
        texture_slots=1,
        color_targets=[
          @rhi.ColorTargetState::new(format=@rhi.TextureFormat::RGBA8),
        ],
      ),
    )

    // Phase 0: nearest
    let cmd0 = dev.begin_commands()
    cmd0.render_pass([@rhi.RenderTargetDesc::new(rt.id())], fn(pass) {
      pass.bind_pipeline(pipe)
      pass.bind_texture(pipe, 0, tex, nearest)
      pass.draw(6, 1)
    })
    dev.end_commands(cmd0)
    let px_nearest = @exwin_rhi.read_texture(rt)
    let g_nearest = centre_green(px_nearest)

    // Phase 1: linear
    let cmd1 = dev.begin_commands()
    cmd1.render_pass([@rhi.RenderTargetDesc::new(rt.id())], fn(pass) {
      pass.bind_pipeline(pipe)
      pass.bind_texture(pipe, 0, tex, linear)
      pass.draw(6, 1)
    })
    dev.end_commands(cmd1)
    let px_linear = @exwin_rhi.read_texture(rt)
    let g_linear = centre_green(px_linear)
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px_linear)

    if opts.window {
      let sc = @exwin_rhi.open(dev, opts)
      let swap_pipe = sc.create_pipeline_desc(
        @rhi.PipelineDesc::graphics(
          vert,
          frag,
          vert_entry=vs_entry,
          frag_entry=fs_entry,
          texture_slots=1,
          color_targets=[
            @rhi.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      let _ = @exwin_rhi.run_window(sc, opts, (_f) => {
        let cmd = sc.begin_frame()
        cmd.bind_pipeline(swap_pipe)
        cmd.bind_texture(swap_pipe, 0, tex, linear)
        cmd.draw(6, 1)
        sc.end_frame(cmd)
      })
      swap_pipe.destroy()
      sc.destroy()
    }

    let errs = dev.validation_errors()
    pipe.destroy()
    rt.destroy()
    linear.destroy()
    nearest.destroy()
    tex.destroy()
    dev.destroy()
    let nearest_sharp = g_nearest < 10 || g_nearest > 245
    let linear_blended = g_linear >= 100 && g_linear <= 155
    if nearest_sharp && linear_blended && errs == 0 {
      println(
        "[rhi/sampler] OK — nearest centre green=\{g_nearest}, linear centre green=\{g_linear} (0 validation errors)",
      )
    } else {
      println(
        "[rhi/sampler] FAIL — g_nearest=\{g_nearest} g_linear=\{g_linear} validation_errors=\{errs}",
      )
    }
  } catch {
    err => println("[rhi/sampler] FAIL — \{err}")
  }
}
