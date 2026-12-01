// android/headless-smoke — on-device headless verification (design L2).
//
// Runs identically as an adb-pushed executable and inside the NativeActivity
// APK: creates a headless Vulkan device, clears one offscreen target and draws
// a fullscreen triangle into another, reads both back and asserts the pixels.
// Prints one `OK — …` / `FAIL — …` line per the example contract.

fn near(actual : Int, expected : Int, tol : Int) -> Bool {
  let diff = if actual > expected { actual - expected } else { expected - actual }
  diff <= tol
}

fn main {
  try {
    let dev = @tycho.Device::new_desc(
      @tycho.DeviceDesc::new("android-headless-smoke", headless=true),
    )
    let caps = dev.capabilities()
    println("device: \{caps.device_name} api=\{caps.api_version}")
    let clear = @tycho.ClearColor::rgba(0.1, 0.2, 0.4, 1.0)
    let rt_clear = dev.create_render_target(
      64,
      64,
      @tycho.TextureFormat::RGBA8,
      @tycho.SampleCount::X1,
    )
    let rt_tri = dev.create_render_target(
      64,
      64,
      @tycho.TextureFormat::RGBA8,
      @tycho.SampleCount::X1,
    )
    let pipe = dev.create_graphics_pipeline(
      @tycho.PipelineDesc::graphics(
        spv_vert,
        spv_frag,
        color_targets=[
          @tycho.ColorTargetState::new(format=@tycho.TextureFormat::RGBA8),
        ],
      ),
    )
    // Pass 1: clear only.
    let cmd1 = dev.begin_commands()
    cmd1.render_pass(
      [@tycho.RenderTargetDesc::new(rt_clear.id(), clear_color=clear)],
      fn(_pass) { () },
    )
    dev.end_commands(cmd1)
    // Pass 2: clear + fullscreen triangle (no vertex buffer).
    let cmd2 = dev.begin_commands()
    cmd2.render_pass(
      [@tycho.RenderTargetDesc::new(rt_tri.id(), clear_color=clear)],
      fn(pass) {
        pass.bind_pipeline(pipe)
        pass.draw(3, 1)
      },
    )
    dev.end_commands(cmd2)
    let pc = rt_clear.readback()
    let pt = rt_tri.readback()
    // Optional screenshot (TYCHO_SCREENSHOT), matching the exwin contract.
    match @env.get_env_var("TYCHO_SCREENSHOT") {
      Some(path) =>
        if path != "" {
          let status = try {
            @image.save_png_rgba(path, 64, 64, Bytes::from_array(pt))
            "ok"
          } catch {
            _ => "failed"
          }
          println("[android/headless-smoke] screenshot=" + path + " " + status)
        }
      None => ()
    }
    let ci = ((32 * 64) + 32) * 4
    let corner = (pc[0].to_int(), pc[1].to_int(), pc[2].to_int())
    let center = (pt[ci].to_int(), pt[ci + 1].to_int(), pt[ci + 2].to_int())
    let errs = dev.validation_errors()
    pipe.destroy()
    rt_clear.destroy()
    rt_tri.destroy()
    dev.destroy()
    let clear_ok = near(corner.0, 25, 2) && near(corner.1, 51, 2) &&
      near(corner.2, 102, 2)
    let tri_ok = near(center.0, 64, 2) && near(center.1, 128, 2) &&
      near(center.2, 191, 2)
    if clear_ok && tri_ok && errs == 0 {
      println(
        "[android/headless-smoke] OK — offscreen clear+triangle (64x64, 0 validation errors)",
      )
    } else {
      println(
        "[android/headless-smoke] FAIL — corner=\{corner} center=\{center} validation_errors=\{errs}",
      )
    }
  } catch {
    err => println("[android/headless-smoke] FAIL — \{err}")
  }
}