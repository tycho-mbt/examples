// rhi/sampler — RHI sampler state: nearest vs linear on a 2x2 checker.
// Default headless offscreen verification; pass `--window` (or TYCHO_WINDOW=1) for screen rendering.

///|
fn centre_green(pixels : FixedArray[Byte]) -> Int {
  pixels[(300 * 800 + 400) * 4 + 1].to_int()
}

///|
fn main {
  try {
    let opts = @exwin.Options::parse("rhi/sampler")
    let show_win = opts.window
    let dev = @rhi.Device::new_desc(
      @rhi.DeviceDesc::new("Tycho RHI Sampler", validation=true, headless=!show_win),
    )
    let vert = @shader.compile_glsl(
      "examples/rhi/sampler/shader.vert",
      @shader.ShaderStage::Vertex,
    )
    let frag = @shader.compile_glsl(
      "examples/rhi/sampler/shader.frag",
      @shader.ShaderStage::Fragment,
    )
    let checker : Bytes = Bytes::from_array([
      0, 0, 0, 255, 255, 255, 255, 255,
      255, 255, 255, 255, 0, 0, 0, 255,
    ])
    let tex = dev.create_texture(2, 2, checker)
    let nearest = dev.create_sampler_desc(
      @rhi.SamplerDesc::new(
        mag=@rhi.Filter::Nearest,
        min=@rhi.Filter::Nearest,
        address=@rhi.AddressMode::ClampToEdge,
      ),
    )
    let linear = dev.create_sampler_desc(
      @rhi.SamplerDesc::new(
        mag=@rhi.Filter::Linear,
        min=@rhi.Filter::Linear,
        address=@rhi.AddressMode::ClampToEdge,
      ),
    )
    let mut g_nearest = 0
    let mut g_linear = 0
    if show_win {
      let sc = @exwin_rhi.open(dev, opts)
      let pipe = sc.create_pipeline_desc(
        @rhi.PipelineDesc::new(vert, frag, texture_slots=1),
      )
      for phase = 0; phase < 2; phase = phase + 1 {
        let samp = if phase == 0 { nearest } else { linear }
        let cmd = sc.begin_frame()
        cmd.bind_pipeline(pipe)
        cmd.bind_texture(pipe, 0, tex, samp)
        cmd.draw(6, 1)
        sc.end_frame(cmd)
        let px = sc.readback()
        let g = centre_green(px)
        if phase == 0 {
          g_nearest = g
        } else {
          g_linear = g
          @exwin_rhi.capture(opts, sc, px)
        }
      }
      while @exwin_rhi.next_frame(sc) {
        let cmd = sc.begin_frame()
        cmd.bind_pipeline(pipe)
        cmd.bind_texture(pipe, 0, tex, linear)
        cmd.draw(6, 1)
        sc.end_frame(cmd)
      }
      pipe.destroy()
      sc.destroy()
    } else {
      let rt = dev.create_render_target(800, 600, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
      let pipe = dev.create_graphics_pipeline(
        @rhi.PipelineDesc::new(
          vert,
          frag,
          texture_slots=1,
          color_format=@rhi.TextureFormat::RGBA8,
        ),
      )
      for phase = 0; phase < 2; phase = phase + 1 {
        let samp = if phase == 0 { nearest } else { linear }
        let cmd = dev.begin_commands()
        cmd.begin_render_pass([@rhi.RenderTargetDesc::new(rt.id())], @rhi.DepthTargetDesc::new(0))
        cmd.bind_pipeline(pipe)
        cmd.bind_texture(pipe, 0, tex, samp)
        cmd.draw(6, 1)
        cmd.end_render_pass()
        dev.end_commands(cmd)
        let px = rt.readback()
        let g = centre_green(px)
        if phase == 0 {
          g_nearest = g
        } else {
          g_linear = g
          opts.capture(800, 600, px)
        }
      }
      pipe.destroy()
      rt.destroy()
    }
    let errs = dev.validation_errors()
    linear.destroy()
    nearest.destroy()
    tex.destroy()
    dev.destroy()
    println(
      "[rhi/sampler] centre green: nearest=\{g_nearest}, linear=\{g_linear}",
    )
    let linear_ok = (g_linear >= 124 && g_linear <= 131) ||
      (g_linear >= 184 && g_linear <= 191)
    if g_nearest < 30 && linear_ok && errs == 0 {
      println("[rhi/sampler] OK — sampler state changed the sampled result (0 validation errors)")
    } else {
      println("[rhi/sampler] FAIL — g_nearest=\{g_nearest} g_linear=\{g_linear} errs=\{errs}")
    }
  } catch {
    err => println("[rhi/sampler] FAIL — \{err}")
  }
}
