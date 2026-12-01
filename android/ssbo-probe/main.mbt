// android/ssbo-probe — same as ubo-probe but the colour lives in a STORAGE
// buffer (the path 3D materials use). Isolates SSBO-update visibility.

fn centre(px : FixedArray[Byte]) -> (Int, Int, Int) {
  let i = ((32 * 64) + 32) * 4
  (px[i].to_int(), px[i + 1].to_int(), px[i + 2].to_int())
}

fn render(dev : @tycho.Device, rt : @tycho.Texture, pipe : @tycho.Pipeline, sb : @tycho.Buffer) -> Unit raise {
  let cmd = dev.begin_commands()
  cmd.render_pass(
    [@tycho.RenderTargetDesc::new(rt.id(), clear_color=@tycho.ClearColor::rgba(0.0, 0.0, 0.0, 1.0))],
    fn(pass) {
      pass.bind_pipeline(pipe)
      pass.bind_storage(pipe, 0, sb, 0, 16)
      pass.draw(3, 1)
    },
  )
  dev.end_commands(cmd)
}

fn main {
  try {
    let dev = @tycho.Device::new_desc(@tycho.DeviceDesc::new("ssbo-probe", headless=true))
    let rt = dev.create_render_target(64, 64, @tycho.TextureFormat::RGBA8, @tycho.SampleCount::X1)
    let pipe = dev.create_graphics_pipeline(
      @tycho.PipelineDesc::graphics(
        spv_vert,
        spv_frag,
        color_targets=[@tycho.ColorTargetState::new(format=@tycho.TextureFormat::RGBA8)],
        storage_slots=1,
      ),
    )
    let sb = dev.create_buffer(16, @tycho.BufferKind::Storage)
    sb.upload_floats([(1.0 : Float), (0.0 : Float), (0.0 : Float), (1.0 : Float)], 0, 4)
    render(dev, rt, pipe, sb)
    let a = centre(rt.readback())
    sb.upload_floats([(0.0 : Float), (1.0 : Float), (0.0 : Float), (1.0 : Float)], 0, 4)
    render(dev, rt, pipe, sb)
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
          println("[android/ssbo-probe] screenshot=" + path + " " + status)
        }
      None => ()
    }
    let errs = dev.validation_errors()
    pipe.destroy()
    sb.destroy()
    rt.destroy()
    dev.destroy()
    let changed = a != b
    if changed && errs == 0 {
      println("[android/ssbo-probe] OK — SSBO update visible: first=\{a} second=\{b}")
    } else {
      println("[android/ssbo-probe] FAIL — first=\{a} second=\{b} changed=\{changed} errs=\{errs}")
    }
  } catch {
    err => println("[android/ssbo-probe] FAIL — \{err}")
  }
}