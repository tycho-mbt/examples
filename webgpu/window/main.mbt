// webgpu/window — the Tycho RHI presenting to a real window on WebGPU.
//
// Exercises the surface path: `tycho/window` hands its native handles to
// `WGPUSurface` (X11 `Window`, Wayland `wl_surface`, Win32 `HWND`, or the macOS
// `CAMetalLayer`), the swapchain acquires a back buffer per frame, and
// `enable_readback` copies it out before the present so the pixels can be
// checked headlessly.
//
// The window closes itself after three frames. Hosts without libwgpu_native /
// Dawn report SKIP; hosts with no display report a FAIL that names the reason.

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
/// Reads one pixel as RGB, undoing the byte order of a BGRA surface.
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
  if !@tycho.webgpu_available() {
    println("[webgpu/window] SKIP — no WebGPU native library on this host")
    return
  }
  let width = 320
  let height = 240
  let clear = (26, 51, 102)
  let frames = 3
  try {
    let dev = @tycho.Device::new_desc(
      @tycho.DeviceDesc::new(
        "webgpu/window",
        validation=true,
        headless=false,
        backend=@tycho.BackendKind::WebGpu,
      ),
    )
    let sc = dev.create_swapchain_desc(
      @tycho.SwapchainDesc::new(
        "tycho webgpu/window",
        width,
        height,
        clear_color=@tycho.ClearColor::rgba(0.1, 0.2, 0.4, 1.0),
        enable_readback=true,
      ),
    )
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
    let mut rendered = 0
    for frame = 0; frame < frames; frame = frame + 1 {
      if sc.should_close() {
        break
      }
      sc.sync_size()
      let cmd = sc.begin_frame()
      cmd.bind_pipeline(pipe)
      cmd.draw(3, 1)
      sc.end_frame(cmd)
      rendered = rendered + 1
      @tycho.Swapchain::wait_events()
    }
    let format = sc.color_format()
    let pixels = sc.readback()
    let w = sc.width()
    let h = sc.height()
    if rendered == 0 {
      println("[webgpu/window] FAIL — no frame was presented")
      return
    }
    if pixels.length() != w * h * 4 {
      println(
        "[webgpu/window] FAIL — readback returned \{pixels.length()} bytes for \{w}x\{h}",
      )
      return
    }
    let errors = dev.validation_errors()
    let background = pixel(pixels, w, 2, 2, format)
    let center = pixel(pixels, w, w / 2, h / 2, format)
    if errors != 0 {
      println("[webgpu/window] FAIL — \{errors} validation error(s)")
      return
    }
    if !close_to(background, clear, 3) {
      println(
        "[webgpu/window] FAIL — background is \{rgb_text(background)}, expected \{rgb_text(clear)}",
      )
      return
    }
    if close_to(center, clear, 6) {
      println("[webgpu/window] FAIL — the triangle was not rasterised")
      return
    }
    println(
      "[webgpu/window] PASS — frames=\{rendered} format=\{format_text(format)} " +
      "background=\{rgb_text(background)} center=\{rgb_text(center)} errors=0",
    )
    pipe.destroy()
    sc.destroy()
    dev.destroy()
  } catch {
    error => println("[webgpu/window] FAIL — \{error}")
  }
}
