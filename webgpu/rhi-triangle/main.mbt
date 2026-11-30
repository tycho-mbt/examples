// webgpu/rhi-triangle — the Tycho RHI on the WebGPU backend.
//
// Uses exactly the same façade as `rhi/triangle` (Device / Pipeline /
// CommandBuffer / Texture), selecting `BackendKind::WebGpu` in the device
// descriptor. The shader artifact is WGSL packed into the same
// `FixedArray[UInt32]` channel Vulkan fills with SPIR-V and DX12 with DXIL.
//
// Headless offscreen verification by default (800x600); `--window` (or
// TYCHO_WINDOW=1) adds the interactive swapchain loop after the checks ran.
// Hosts without libwgpu_native / Dawn report SKIP.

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
/// The verified frame is always 800x600; `--size` only moves the window.
const VERIFY_WIDTH : Int = 800

///|
const VERIFY_HEIGHT : Int = 600

///|
/// RGBA8 bytes of the 0.1/0.2/0.4 clear colour.
const CLEAR_R : Int = 25

///|
const CLEAR_G : Int = 51

///|
const CLEAR_B : Int = 102

///|
fn pixel(px : FixedArray[Byte], w : Int, x : Int, y : Int) -> (Int, Int, Int) {
  let i = (y * w + x) * 4
  if i + 3 >= px.length() {
    return (-1, -1, -1)
  }
  (px[i].to_int(), px[i + 1].to_int(), px[i + 2].to_int())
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
fn main {
  let opts = @exwin.Options::parse("webgpu/rhi-triangle")
  try {
    if !@tycho.webgpu_available() {
      println(
        "[webgpu/rhi-triangle] SKIP — libwgpu_native / libwebgpu_dawn is not loadable on this host",
      )
      return
    }
    let dev = @tycho.Device::new_desc(
      @tycho.DeviceDesc::new(
        opts.name,
        validation=true,
        headless=!opts.window,
        backend=@tycho.BackendKind::WebGpu,
      ),
    )
    let words = @tycho.wgsl_words(triangle_wgsl)
    // One WGSL source drives both stages, like the SPIR-V examples.
    let desc = @tycho.PipelineDesc::graphics(
      words,
      words,
      vert_entry="vs_main",
      frag_entry="fs_main",
      color_targets=[
        @tycho.ColorTargetState::new(format=@tycho.TextureFormat::RGBA8),
      ],
    )
    let rt = dev.create_render_target(
      VERIFY_WIDTH,
      VERIFY_HEIGHT,
      @tycho.TextureFormat::RGBA8,
    )
    let pipe = dev.create_graphics_pipeline(desc)
    let cmd = dev.begin_commands()
    cmd.render_pass(
      [
        @tycho.RenderTargetDesc::new(
          rt,
          clear_color=@tycho.ClearColor::rgba(0.1, 0.2, 0.4, 1.0),
        ),
      ],
      fn(pass : @tycho.RenderPass) {
        pass.bind_pipeline(pipe)
        pass.draw(3, 1)
      },
    )
    dev.end_commands(cmd)
    let px = rt.readback()
    // Capture the exact frame the assertions run on, before teardown.
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)
    let background = pixel(px, VERIFY_WIDTH, 2, 2)
    let center = pixel(px, VERIFY_WIDTH, VERIFY_WIDTH / 2, VERIFY_HEIGHT / 2)
    let errs = dev.validation_errors()
    let size_ok = px.length() == VERIFY_WIDTH * VERIFY_HEIGHT * 4
    let ok = size_ok &&
      errs == 0 &&
      close_to(background, (CLEAR_R, CLEAR_G, CLEAR_B), 3) &&
      !close_to(center, (CLEAR_R, CLEAR_G, CLEAR_B), 6)
    if !ok {
      println(
        "[webgpu/rhi-triangle] FAIL — size_ok=\{size_ok} background=\{rgb_text(background)} center=\{rgb_text(center)} validation_errors=\{errs}",
      )
      pipe.destroy()
      rt.destroy()
      dev.destroy()
      return
    }
    println(
      "[webgpu/rhi-triangle] OK — WGSL triangle over the RHI façade (\{VERIFY_WIDTH}x\{VERIFY_HEIGHT}, background=\{rgb_text(background)}, center=\{rgb_text(center)}, 0 validation errors)",
    )
    // The verification frames already ran; `--window` keeps presenting the same
    // scene until the window is closed or Esc is pressed.
    if opts.window {
      let sc = @exwin_rhi.open(
        dev,
        opts,
        clear_color=@tycho.ClearColor::rgba(0.1, 0.2, 0.4, 1.0),
      )
      let swap_pipe = sc.create_pipeline_desc(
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
      while @exwin_rhi.next_frame(sc) {
        let frame = sc.begin_frame()
        frame.bind_pipeline(swap_pipe)
        frame.draw(3, 1)
        sc.end_frame(frame)
      }
      swap_pipe.destroy()
      sc.destroy()
    }
    pipe.destroy()
    rt.destroy()
    dev.destroy()
  } catch {
    error => println("[webgpu/rhi-triangle] FAIL — \{error}")
  }
}
