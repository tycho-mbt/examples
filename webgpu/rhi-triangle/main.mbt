// webgpu/rhi-triangle — the Tycho RHI on the WebGPU backend.
//
// Uses exactly the same façade as `rhi/triangle` (Device / Pipeline /
// CommandBuffer / Texture), selecting `BackendKind::WebGpu` in the device
// descriptor. The shader artifact is WGSL, packed into the same
// `FixedArray[UInt32]` channel Vulkan fills with SPIR-V and DX12 with DXIL.
//
// Headless: 128x128 offscreen target, verifying the pixels plus
// `validation_errors() == 0`. Hosts without libwgpu_native / Dawn report SKIP.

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
  if !@tycho.webgpu_available() {
    println("[webgpu/rhi-triangle] SKIP — no WebGPU native library on this host")
    return
  }
  let width = 128
  let height = 128
  let clear = (26, 51, 102)
  try {
    let dev = @tycho.Device::new_desc(
      @tycho.DeviceDesc::new(
        "webgpu/rhi-triangle",
        validation=true,
        headless=true,
        backend=@tycho.BackendKind::WebGpu,
      ),
    )
    if dev.backend() != @tycho.BackendKind::WebGpu {
      println("[webgpu/rhi-triangle] FAIL — device reports the wrong backend")
      return
    }
    println("[webgpu/rhi-triangle] adapter=\{dev.capabilities().device_name}")
    let target = dev.create_render_target(width, height, @tycho.TextureFormat::RGBA8)
    // One WGSL source for both stages, exactly like the SPIR-V examples.
    let words = @tycho.wgsl_words(triangle_wgsl)
    let desc = @tycho.PipelineDesc::graphics(
      words,
      words,
      vert_entry="vs_main",
      frag_entry="fs_main",
      color_targets=[
        @tycho.ColorTargetState::new(format=@tycho.TextureFormat::RGBA8),
      ],
    )
    let pipe = dev.create_graphics_pipeline(desc)
    let cmd = dev.begin_commands()
    cmd.render_pass(
      [@tycho.RenderTargetDesc::new(target, clear_color=@tycho.ClearColor::rgba(0.1, 0.2, 0.4, 1.0))],
      fn(pass : @tycho.RenderPass) {
        pass.bind_pipeline(pipe)
        pass.draw(3, 1)
      },
    )
    dev.end_commands(cmd)
    let pixels = target.readback()
    if pixels.length() != width * height * 4 {
      println("[webgpu/rhi-triangle] FAIL — readback returned \{pixels.length()} bytes")
      return
    }
    let errors = dev.validation_errors()
    let background = pixel(pixels, width, 2, 2)
    let center = pixel(pixels, width, width / 2, height / 2)
    if errors != 0 {
      println("[webgpu/rhi-triangle] FAIL — \{errors} validation error(s)")
      return
    }
    if !close_to(background, clear, 3) {
      println(
        "[webgpu/rhi-triangle] FAIL — background is \{rgb_text(background)}, expected \{rgb_text(clear)}",
      )
      return
    }
    if close_to(center, clear, 6) {
      println("[webgpu/rhi-triangle] FAIL — the triangle was not rasterised")
      return
    }
    println(
      "[webgpu/rhi-triangle] PASS — background=\{rgb_text(background)} center=\{rgb_text(center)} errors=0",
    )
    pipe.destroy()
    target.destroy()
    dev.destroy()
  } catch {
    error => println("[webgpu/rhi-triangle] FAIL — \{error}")
  }
}
