// android/ubo-probe — isolates offscreen UBO-update visibility.
//
// Renders a fullscreen triangle whose fragment colour comes from a uniform
// buffer, reads it back, updates the SAME buffer to a new colour, re-renders
// into the SAME target and reads back again. The two readbacks must differ.
// This reproduces (or clears) the stale-UBO behaviour seen in 3D scenes on
// SwiftShader without any 3D-layer involvement.

fn centre(px : FixedArray[Byte]) -> (Int, Int, Int) {
  let i = ((32 * 64) + 32) * 4
  (px[i].to_int(), px[i + 1].to_int(), px[i + 2].to_int())
}

fn render(dev : @tycho.Device, rt : @tycho.Texture, pipe : @tycho.Pipeline, ub : @tycho.Buffer, color : FixedArray[Float]) -> Unit raise {
  let cmd = dev.begin_commands()
  // Upload AFTER begin_commands, exactly like Renderer3D::render_frame does.
  ub.upload_floats(color, 0, 4)
  cmd.render_pass(
    [@tycho.RenderTargetDesc::new(rt.id(), clear_color=@tycho.ClearColor::rgba(0.0, 0.0, 0.0, 1.0))],
    fn(pass) {
      pass.bind_pipeline(pipe)
      pass.bind_uniform(pipe, 0, ub, 0, 16)
      pass.draw(3, 1)
    },
  )
  dev.end_commands(cmd)
}

fn main {
  try {
    let dev = @tycho.Device::new_desc(@tycho.DeviceDesc::new("ubo-probe", headless=true))
    let rt = dev.create_render_target(64, 64, @tycho.TextureFormat::RGBA8, @tycho.SampleCount::X1)
    let pipe = dev.create_graphics_pipeline(
      @tycho.PipelineDesc::graphics(
        spv_vert,
        spv_frag,
        color_targets=[@tycho.ColorTargetState::new(format=@tycho.TextureFormat::RGBA8)],
        uniform_slots=1,
      ),
    )
    let ub = dev.create_buffer(16, @tycho.BufferKind::Uniform)
    render(dev, rt, pipe, ub, [(1.0 : Float), (0.0 : Float), (0.0 : Float), (1.0 : Float)])
    let a = centre(rt.readback())
    render(dev, rt, pipe, ub, [(0.0 : Float), (1.0 : Float), (0.0 : Float), (1.0 : Float)])
    let px = rt.readback()
    let b = centre(px)
    match @env.get_env_var("TYCHO_SCREENSHOT") {
      Some(path) =>
        if path != "" {
          let status = try {
            @image.save_png_rgba(path, 64, 64, Bytes::from_array(px))
            "ok"
          } catch {
            _ => "failed"
          }
          println("[android/ubo-probe] screenshot=" + path + " " + status)
        }
      None => ()
    }
    let errs = dev.validation_errors()
    pipe.destroy()
    ub.destroy()
    rt.destroy()
    dev.destroy()
    let changed = a != b
    if changed && errs == 0 {
      println("[android/ubo-probe] OK — UBO update visible: first=\{a} second=\{b}")
    } else {
      println("[android/ubo-probe] FAIL — first=\{a} second=\{b} changed=\{changed} errs=\{errs}")
    }
  } catch {
    err => println("[android/ubo-probe] FAIL — \{err}")
  }
}