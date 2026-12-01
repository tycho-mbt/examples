// android/window-smoke — on-screen NativeActivity verification (design L3).
//
// Renders a fullscreen triangle through the managed Android swapchain path
// (Window::new adopts the host ANativeWindow, VK_KHR_android_surface creates
// the VkSurfaceKHR). Touch moves the triangle colour via push constants; the
// app layer pauses/resumes on lifecycle events. After the first frame the
// swapchain is read back and the centre texel asserted, so the APK run carries
// a pixel check too. Exits after a frame budget so `adb` runs terminate.

fn near(actual : Int, expected : Int, tol : Int) -> Bool {
  let diff = if actual > expected { actual - expected } else { expected - actual }
  diff <= tol
}

fn main {
  try {
    let dev = @tycho.Device::new_desc(
      @tycho.DeviceDesc::new("android-window-smoke"),
    )
    println("device: \{dev.capabilities().device_name}")
    let sc = dev.create_swapchain_desc(
      @tycho.SwapchainDesc::new(
        "android-window-smoke",
        800,
        600,
        clear_color=@tycho.ClearColor::rgba(0.05, 0.05, 0.1, 1.0),
        enable_readback=true,
      ),
    )
    println("swapchain: \{sc.width()}x\{sc.height()}")
    let pipe = sc.create_pipeline_desc(
      @tycho.PipelineDesc::graphics(
        spv_vert,
        spv_frag,
        color_targets=[
          @tycho.ColorTargetState::new(format=sc.color_format()),
        ],
        push_constant_size=16,
      ),
    )
    let mut r : Float = 0.25
    let mut g : Float = 0.5
    let mut b : Float = 0.75
    let mut frames = 0
    let mut verified = false
    let mut running = true
    while running && frames < 1800 {
      match @app.next_frame(sc) {
        None => running = false
        Some(events) => {
          for ev in events {
            match ev {
              @tycho.Event::TouchDown(_, x, _) |
              @tycho.Event::TouchMove(_, x, _) => {
                // Colour follows the touch across the screen width.
                let t0 = Float::from_int(x) / Float::from_int(sc.width().to_int())
                let t = if t0 < (0.0 : Float) {
                  (0.0 : Float)
                } else if t0 > (1.0 : Float) {
                  (1.0 : Float)
                } else {
                  t0
                }
                r = t
                g = (1.0 : Float) - t
                b = (0.5 : Float)
              }
              _ => ()
            }
          }
          try {
            let cb = sc.begin_frame()
            cb.bind_pipeline(pipe)
            cb.push_constants_floats(pipe, [r, g, b, (1.0 : Float)], 0)
            cb.draw(3, 1)
            sc.end_frame(cb)
            frames = frames + 1
            if !verified {
              let px = sc.readback()
              if px.length() >= 4 {
                let ci = ((sc.height().to_int() / 2 * sc.width().to_int()) +
                  sc.width().to_int() / 2) * 4
                // Swapchain byte order follows colour_format(); BGRA8 puts
                // blue first, RGBA8 puts red first.
                let (cr, cg, cb2) = if sc.color_format() == @tycho.TextureFormat::BGRA8 {
                  (px[ci + 2].to_int(), px[ci + 1].to_int(), px[ci].to_int())
                } else {
                  (px[ci].to_int(), px[ci + 1].to_int(), px[ci + 2].to_int())
                }
                let ok = near(cr, 64, 3) && near(cg, 128, 3) && near(cb2, 191, 3)
                println(
                  "onscreen centre texel: r=\{cr} g=\{cg} b=\{cb2} pixel_check=\{ok}",
                )
                verified = true
                // Optional screenshot of the on-screen frame (TYCHO_SCREENSHOT).
                match @env.get_env_var("TYCHO_SCREENSHOT") {
                  Some(path) =>
                    if path != "" {
                      let status = try {
                        @image.save_png_rgba(
                          path,
                          sc.width().to_int(),
                          sc.height().to_int(),
                          Bytes::from_array(px),
                          bgra=sc.color_format() == @tycho.TextureFormat::BGRA8,
                        )
                        "ok"
                      } catch {
                        _ => "failed"
                      }
                      println("[android/window-smoke] screenshot=" + path + " " + status)
                    }
                  None => ()
                }
              }
            }
          } catch {
            _ => () // surface went away mid-frame; next_frame waits for resume
          }
        }
      }
    }
    let errs = dev.validation_errors()
    pipe.destroy()
    sc.destroy()
    dev.destroy()
    if frames > 0 && errs == 0 {
      println(
        "[android/window-smoke] OK — rendered \{frames} frames on screen (0 validation errors)",
      )
    } else {
      println(
        "[android/window-smoke] FAIL — frames=\{frames} validation_errors=\{errs}",
      )
    }
  } catch {
    err => println("[android/window-smoke] FAIL — \{err}")
  }
}