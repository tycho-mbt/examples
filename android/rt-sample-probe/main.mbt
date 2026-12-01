// android/rt-sample-probe — isolates sampling a JUST-RENDERED texture.
//
// Mirrors the 3D renderer's hdr -> tonemap -> output path: render a colour into
// texture A, then sample A in a second pass that writes texture B, and read B
// back. Update the colour, re-render A, re-sample into B, read B again. The two
// readbacks of B must differ. If B is stale, the render-target -> shader-read
// transition is the culprit behind the 3D pixel-diff failures on SwiftShader.

fn centre(px : FixedArray[Byte]) -> (Int, Int, Int) {
  let i = ((32 * 64) + 32) * 4
  (px[i].to_int(), px[i + 1].to_int(), px[i + 2].to_int())
}

fn render_color(dev : @tycho.Device, a : @tycho.Texture, pipe : @tycho.Pipeline, ub : @tycho.Buffer) -> Unit raise {
  let cmd = dev.begin_commands()
  cmd.render_pass(
    [@tycho.RenderTargetDesc::new(a.id(), clear_color=@tycho.ClearColor::rgba(0.0, 0.0, 0.0, 1.0))],
    fn(pass) {
      pass.bind_pipeline(pipe)
      pass.bind_uniform(pipe, 0, ub, 0, 16)
      pass.draw(3, 1)
    },
  )
  dev.end_commands(cmd)
}

fn sample_into(dev : @tycho.Device, a : @tycho.Texture, b : @tycho.Texture, pipe : @tycho.Pipeline, samp : @tycho.Sampler) -> Unit raise {
  let cmd = dev.begin_commands()
  cmd.render_pass(
    [@tycho.RenderTargetDesc::new(b.id(), clear_color=@tycho.ClearColor::rgba(0.0, 0.0, 0.0, 1.0))],
    fn(pass) {
      pass.bind_pipeline(pipe)
      pass.bind_texture(pipe, 0, a, samp)
      pass.draw(3, 1)
    },
  )
  dev.end_commands(cmd)
}

// Both passes recorded into ONE command buffer (the 3D render_frame shape):
// the source is a colour attachment, then immediately a sampled texture, with
// only an intra-command-buffer barrier between them.
fn render_and_sample(dev : @tycho.Device, a : @tycho.Texture, b : @tycho.Texture, cpipe : @tycho.Pipeline, spipe : @tycho.Pipeline, ub : @tycho.Buffer, samp : @tycho.Sampler) -> Unit raise {
  let cmd = dev.begin_commands()
  cmd.render_pass(
    [@tycho.RenderTargetDesc::new(a.id(), clear_color=@tycho.ClearColor::rgba(0.0, 0.0, 0.0, 1.0))],
    fn(pass) {
      pass.bind_pipeline(cpipe)
      pass.bind_uniform(cpipe, 0, ub, 0, 16)
      pass.draw(3, 1)
    },
  )
  cmd.render_pass(
    [@tycho.RenderTargetDesc::new(b.id(), clear_color=@tycho.ClearColor::rgba(0.0, 0.0, 0.0, 1.0))],
    fn(pass) {
      pass.bind_pipeline(spipe)
      pass.bind_texture(spipe, 0, a, samp)
      pass.draw(3, 1)
    },
  )
  dev.end_commands(cmd)
}

fn main {
  try {
    let dev = @tycho.Device::new_desc(@tycho.DeviceDesc::new("rt-sample-probe", headless=true))
    let a = dev.create_render_target(64, 64, @tycho.TextureFormat::RGBA16F, @tycho.SampleCount::X1)
    let b = dev.create_render_target(64, 64, @tycho.TextureFormat::RGBA8, @tycho.SampleCount::X1)
    let color_pipe = dev.create_graphics_pipeline(
      @tycho.PipelineDesc::graphics(
        spv_vert,
        spv_color,
        color_targets=[@tycho.ColorTargetState::new(format=@tycho.TextureFormat::RGBA16F)],
        uniform_slots=1,
      ),
    )
    let sample_pipe = dev.create_graphics_pipeline(
      @tycho.PipelineDesc::graphics(
        spv_vert,
        spv_sample,
        color_targets=[@tycho.ColorTargetState::new(format=@tycho.TextureFormat::RGBA8)],
        texture_slots=1,
      ),
    )
    let ub = dev.create_buffer(16, @tycho.BufferKind::Uniform)
    let samp = dev.create_sampler()

    ub.upload_floats([(1.0 : Float), (0.0 : Float), (0.0 : Float), (1.0 : Float)], 0, 4)
    render_and_sample(dev, a, b, color_pipe, sample_pipe, ub, samp)
    let first = centre(b.readback())

    ub.upload_floats([(0.0 : Float), (1.0 : Float), (0.0 : Float), (1.0 : Float)], 0, 4)
    render_and_sample(dev, a, b, color_pipe, sample_pipe, ub, samp)
    let px = b.readback()
    let second = centre(px)

    match @env.get_env_var("TYCHO_SCREENSHOT") {
      Some(path) =>
        if path != "" {
          let status = try {
            @image.save_png_rgba(path, 64, 64, Bytes::from_array(px))
            "ok"
          } catch {
            _ => "failed"
          }
          println("[android/rt-sample-probe] screenshot=" + path + " " + status)
        }
      None => ()
    }

    let errs = dev.validation_errors()
    color_pipe.destroy()
    sample_pipe.destroy()
    ub.destroy()
    samp.destroy()
    a.destroy()
    b.destroy()
    dev.destroy()
    let changed = first != second
    if changed && errs == 0 {
      println("[android/rt-sample-probe] OK — re-rendered source visible: first=\{first} second=\{second}")
    } else {
      println("[android/rt-sample-probe] FAIL — first=\{first} second=\{second} changed=\{changed} errs=\{errs}")
    }
  } catch {
    err => println("[android/rt-sample-probe] FAIL — \{err}")
  }
}