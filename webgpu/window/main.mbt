// webgpu/window — WebGPU presentation through `laplaceliu/tycho`.
//
// Window-only by design: presentation is the thing being verified, so the
// swapchain is created even without `--window` (the same shape as
// `dx12/present`). `tycho/window` hands its native handles to `WGPUSurface`
// (X11 `Window`, Wayland `wl_surface`, Win32 `HWND`, macOS `CAMetalLayer`), the
// swapchain acquires a back buffer per frame, and `enable_readback` copies it
// out before the present so the pixels can be checked.
//
// Reports SKIP when the host has no WebGPU library or refuses a surface, so the
// gate stays honest on session-0 runners.

///|
let triangle_wgsl : String =
  "struct VOut {\n" +
  "  @builtin(position) pos : vec4f,\n" +
  "  @location(0) color : vec3f,\n" +
  "};\n" +
  "\n" +
  "@vertex\n" +
  "fn vs_main(@builtin(vertex_index) index : u32) -> VOut {\n" +
  "  var positions = array<vec2f, 3>(\n" +
  "    vec2f(-0.7, -0.6),\n" +
  "    vec2f(0.7, -0.6),\n" +
  "    vec2f(0.0, 0.8),\n" +
  "  );\n" +
  "  var colors = array<vec3f, 3>(\n" +
  "    vec3f(1.0, 0.0, 0.0),\n" +
  "    vec3f(0.0, 1.0, 0.0),\n" +
  "    vec3f(0.0, 0.0, 1.0),\n" +
  "  );\n" +
  "  var out : VOut;\n" +
  "  out.pos = vec4f(positions[index], 0.0, 1.0);\n" +
  "  out.color = colors[index];\n" +
  "  return out;\n" +
  "}\n" +
  "\n" +
  "@fragment\n" +
  "fn fs_main(input : VOut) -> @location(0) vec4f {\n" +
  "  return vec4f(input.color, 1.0);\n" +
  "}\n"

///|
/// RGBA8 bytes of the 0.1/0.2/0.4 clear colour.
const CLEAR_R : Int = 25

///|
const CLEAR_G : Int = 51

///|
const CLEAR_B : Int = 102

///|
/// Reads one pixel as RGB, undoing the byte order of a BGRA surface (Vulkan/X11
/// surfaces commonly hand back BGRA while the offscreen examples see RGBA).
fn pixel(
  px : FixedArray[Byte],
  w : Int,
  x : Int,
  y : Int,
  format : @tycho.TextureFormat,
) -> (Int, Int, Int) {
  let i = (y * w + x) * 4
  if i + 3 >= px.length() {
    return (-1, -1, -1)
  }
  match format {
    @tycho.TextureFormat::BGRA8 | @tycho.TextureFormat::BGRA8Srgb =>
      (px[i + 2].to_int(), px[i + 1].to_int(), px[i].to_int())
    _ => (px[i].to_int(), px[i + 1].to_int(), px[i + 2].to_int())
  }
}

///|
fn int_abs(v : Int) -> Int {
  if v < 0 { -v } else { v }
}

///|
fn close_to(actual : (Int, Int, Int), expected : (Int, Int, Int), tolerance : Int) -> Bool {
  let (ar, ag, ab) = actual
  let (er, eg, eb) = expected
  int_abs(ar - er) <= tolerance &&
  int_abs(ag - eg) <= tolerance &&
  int_abs(ab - eb) <= tolerance
}

///|
fn rgb_text(c : (Int, Int, Int)) -> String {
  let (r, g, b) = c
  "(\{r}, \{g}, \{b})"
}

///|
fn format_text(format : @tycho.TextureFormat) -> String {
  match format {
    @tycho.TextureFormat::RGBA8 => "RGBA8"
    @tycho.TextureFormat::BGRA8 => "BGRA8"
    @tycho.TextureFormat::RGBA8Srgb => "RGBA8Srgb"
    @tycho.TextureFormat::BGRA8Srgb => "BGRA8Srgb"
    @tycho.TextureFormat::RGBA16F => "RGBA16F"
    @tycho.TextureFormat::RG16F => "RG16F"
    @tycho.TextureFormat::R8 => "R8"
    @tycho.TextureFormat::RGBA32F => "RGBA32F"
    @tycho.TextureFormat::Depth32F => "Depth32F"
    @tycho.TextureFormat::Depth24Stencil8 => "Depth24Stencil8"
  }
}

///|
fn main {
  let opts = @exwin.Options::parse("webgpu/window")
  try {
    if !@tycho.webgpu_available() {
      println(
        "[webgpu/window] SKIP — libwgpu_native / libwebgpu_dawn is not loadable on this host",
      )
      return
    }
    let dev = @tycho.Device::new_desc(
      @tycho.DeviceDesc::new(
        opts.name,
        validation=true,
        headless=false,
        backend=@tycho.BackendKind::WebGpu,
      ),
    )
    // Presentation is the subject, so the swapchain is required either way.
    let sc = try {
      @exwin_rhi.open(
        dev,
        opts,
        clear_color=@tycho.ClearColor::rgba(0.1, 0.2, 0.4, 1.0),
      )
    } catch {
      @tycho.RhiError::SwapchainFailed(_) => {
        println("[webgpu/window] SKIP — this host refuses a WebGPU presentation surface")
        dev.destroy()
        return
      }
      error => raise error
    }
    let words = @tycho.wgsl_words(triangle_wgsl)
    let pipe = sc.create_pipeline_desc(
      @tycho.PipelineDesc::graphics(
        words,
        words,
        vert_entry="vs_main",
        frag_entry="fs_main",
        color_targets=[
          @tycho.ColorTargetState::new(format=sc.color_format()),
        ],
      ),
    )
    let verified_frames = 3
    let mut frames = 0
    let mut captured : FixedArray[Byte] = []
    while frames < verified_frames && @exwin_rhi.next_frame(sc) {
      let cmd = sc.begin_frame()
      cmd.bind_pipeline(pipe)
      cmd.draw(3, 1)
      sc.end_frame(cmd)
      if frames == 0 {
        captured = sc.readback()
        @exwin_rhi.capture(opts, sc, captured)
      }
      frames = frames + 1
    }
    // The verification frames are done; `--window` keeps presenting until the
    // window is closed or Esc is pressed.
    if opts.window {
      while @exwin_rhi.next_frame(sc) {
        let cmd = sc.begin_frame()
        cmd.bind_pipeline(pipe)
        cmd.draw(3, 1)
        sc.end_frame(cmd)
      }
    }
    let format = sc.color_format()
    let w = sc.width()
    let h = sc.height()
    let background = pixel(captured, w, 2, 2, format)
    let center = pixel(captured, w, w / 2, h / 2, format)
    let errs = dev.validation_errors()
    let size_ok = captured.length() == w * h * 4
    let pixel_ok = size_ok &&
      close_to(background, (CLEAR_R, CLEAR_G, CLEAR_B), 3) &&
      !close_to(center, (CLEAR_R, CLEAR_G, CLEAR_B), 6)
    let frames_ok = frames == verified_frames
    let _ = dev.wait_idle()
    pipe.destroy()
    sc.destroy()
    dev.destroy()
    if frames_ok && pixel_ok && errs == 0 {
      println(
        "[webgpu/window] OK — presented \{frames} frames over \{format_text(format)} (\{w}x\{h}, background=\{rgb_text(background)}, center=\{rgb_text(center)}, 0 validation errors)",
      )
    } else {
      println(
        "[webgpu/window] FAIL — frames=\{frames} size_ok=\{size_ok} pixel_ok=\{pixel_ok} background=\{rgb_text(background)} center=\{rgb_text(center)} validation_errors=\{errs}",
      )
    }
  } catch {
    error => println("[webgpu/window] FAIL — \{error}")
  }
}
