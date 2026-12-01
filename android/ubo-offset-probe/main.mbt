// android/ubo-offset-probe — does SwiftShader read a HIGH-OFFSET UBO field?
//
// The 3D FrameUBO is 272 bytes and fog lives at offset 240. This probe uses a
// 272-byte UBO whose colour field sits at offset 240 (15 vec4 of padding before
// it), exactly like fogColor. Render, read back, update the field at 240,
// re-render, read back. If the second readback is stale/zero, SwiftShader mishandles
// large/high-offset uniform ranges — the root of the 3D fog/sheen failures.

fn centre(px : FixedArray[Byte]) -> (Int, Int, Int) {
  let i = ((32 * 64) + 32) * 4
  (px[i].to_int(), px[i + 1].to_int(), px[i + 2].to_int())
}

fn render(dev : @tycho.Device, rt : @tycho.Texture, pipe : @tycho.Pipeline, ub : @tycho.Buffer, color : FixedArray[Float]) -> Unit raise {
  let cmd = dev.begin_commands()
  ub.upload_floats(color, 240, 4)
  cmd.render_pass(
    [@tycho.RenderTargetDesc::new(rt.id(), clear_color=@tycho.ClearColor::rgba(0.0, 0.0, 0.0, 1.0))],
    fn(pass) {
      pass.bind_pipeline(pipe)
      pass.bind_uniform(pipe, 0, ub, 0, 272)
      pass.draw(3, 1)
    },
  )
  dev.end_commands(cmd)
}

fn main {
  try {
    let dev = @tycho.Device::new_desc(@tycho.DeviceDesc::new("ubo-offset-probe", headless=true))
    let rt = dev.create_render_target(64, 64, @tycho.TextureFormat::RGBA8, @tycho.SampleCount::X1)
    let pipe = dev.create_graphics_pipeline(
      @tycho.PipelineDesc::graphics(
        spv_vert,
        spv_frag,
        color_targets=[@tycho.ColorTargetState::new(format=@tycho.TextureFormat::RGBA8)],
        uniform_slots=1,
      ),
    )
    let ub = dev.create_buffer(272, @tycho.BufferKind::Uniform)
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
          println("[android/ubo-offset-probe] screenshot=" + path + " " + status)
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
      println("[android/ubo-offset-probe] OK — offset-240 field visible: first=\{a} second=\{b}")
    } else {
      println("[android/ubo-offset-probe] FAIL — first=\{a} second=\{b} changed=\{changed} errs=\{errs}")
    }
  } catch {
    err => println("[android/ubo-offset-probe] FAIL — \{err}")
  }
}