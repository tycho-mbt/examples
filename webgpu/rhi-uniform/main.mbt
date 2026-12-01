// webgpu/rhi-uniform — a uniform buffer through the Tycho RHI on WebGPU.
//
// The vertex shader scales the quad by `params.xy`, read from a `@group(0)
// @binding(0) var<uniform>`. The upload goes through `bind_uniform`, which the
// WebGPU backend turns into an immutable `WGPUBindGroup` created from the
// pipeline's automatic layout (no hand-written bind group layout).
//
// The uniform scales the quad to half size, so a point that was inside the
// unscaled quad (ndc 0.7, 0.7) must now be background while a point inside the
// scaled quad (ndc 0.2, 0.2) must still be covered: that only holds when the
// uniform reached the shader.
//
// Headless offscreen verification by default (800x600); `--window` adds the
// interactive swapchain loop. Hosts without libwgpu_native / Dawn report SKIP.

///|
let quad_wgsl : String =
  "struct VOut {\n" +
  "  @builtin(position) pos : vec4f,\n" +
  "  @location(0) color : vec3f,\n" +
  "};\n" +
  "\n" +
  "@group(0) @binding(0) var<uniform> params : vec4f;\n" +
  "\n" +
  "@vertex\n" +
  "fn vs_main(@location(0) position : vec2f, @location(1) color : vec3f) -> VOut {\n" +
  "  var out : VOut;\n" +
  "  out.pos = vec4f(position * params.xy, 0.0, 1.0);\n" +
  "  out.color = color;\n" +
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
const VERTEX_STRIDE : Int = 20

///|
/// Position scale in `params.xy`; the quad is authored at +-0.8 NDC.
const UNIFORM_SCALE : Float = 0.5

///|
let quad_vertices : FixedArray[Float] = [
  (-0.8 : Float), (-0.8 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (0.8 : Float), (-0.8 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
  (0.8 : Float), (0.8 : Float), (0.0 : Float), (0.0 : Float), (1.0 : Float),
  (-0.8 : Float), (0.8 : Float), (1.0 : Float), (1.0 : Float), (0.0 : Float),
]

///|
let quad_indices : FixedArray[UInt32] = [
  (0 : UInt32), (1 : UInt32), (2 : UInt32),
  (0 : UInt32), (2 : UInt32), (3 : UInt32),
]

///|
fn pixel(px : FixedArray[Byte], w : Int, x : Int, y : Int) -> (Int, Int, Int) {
  let i = (y * w + x) * 4
  if i + 3 >= px.length() {
    return (-1, -1, -1)
  }
  (px[i].to_int(), px[i + 1].to_int(), px[i + 2].to_int())
}

///|
fn at_ndc(ndc_x : Float, ndc_y : Float) -> (Int, Int) {
  let x = ((ndc_x.to_double() * 0.5 + 0.5) * VERIFY_WIDTH.to_double()).to_int()
  let y = ((0.5 - ndc_y.to_double() * 0.5) * VERIFY_HEIGHT.to_double()).to_int()
  (x, y)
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
  let opts = @exwin.Options::parse("webgpu/rhi-uniform")
  try {
    if !@wgpu.available() {
      println(
        "[webgpu/rhi-uniform] SKIP — libwgpu_native / libwebgpu_dawn is not loadable on this host",
      )
      return
    }
    let dev = @rhi.Device::new_desc(
      @rhi.DeviceDesc::new(
        opts.name,
        validation=true,
        headless=!opts.window,
        backend=@rhi.BackendKind::WebGpu,
      ),
    )
    let vertex_buffer = dev.create_buffer_with(
      quad_vertices.length() * 4,
      @rhi.BufferKind::Vertex, @rhi.MemoryLocation::CpuToGpu)
    vertex_buffer.upload_floats(quad_vertices, 0, -1)
    let index_buffer = dev.create_buffer_usage(
      quad_indices.length() * 4,
      @rhi.BufferUsage::index(), @rhi.MemoryLocation::CpuToGpu)
    index_buffer.upload_uint32(quad_indices, 0, -1)
    let uniform_buffer = dev.create_buffer_with(16, @rhi.BufferKind::Uniform, @rhi.MemoryLocation::CpuToGpu)
    uniform_buffer.upload_floats([
      UNIFORM_SCALE,
      UNIFORM_SCALE,
      (0.0 : Float),
      (0.0 : Float),
    ], 0, -1)
    let words = @wgpu.wgsl_words(quad_wgsl)
    let desc = @rhi.PipelineDesc::graphics(
      words,
      words,
      vert_entry="vs_main",
      frag_entry="fs_main",
      vertex_layouts=[
        @rhi.VertexBufferLayout::new(
          VERTEX_STRIDE,
          [
            @rhi.VertexAttribute::new(0, @rhi.VertexFormat::Float2, 0),
            @rhi.VertexAttribute::new(1, @rhi.VertexFormat::Float3, 8),
          ],
        ),
      ],
      uniform_slots=1,
      uniform_bindings=[0],
      color_targets=[
        @rhi.ColorTargetState::new(format=@rhi.TextureFormat::RGBA8),
      ],
    )
    let rt = dev.create_render_target(
      VERIFY_WIDTH,
      VERIFY_HEIGHT,
      @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    let pipe = dev.create_graphics_pipeline(desc)
    let cmd = dev.begin_commands()
    cmd.render_pass(
      [
        @rhi.RenderTargetDesc::new(rt.id(),
          clear_color=@rhi.ClearColor::rgba(0.1, 0.2, 0.4, 1.0),
        ),
      ],
      fn(pass : @rhi.RenderPass) {
        pass.bind_pipeline(pipe)
        pass.bind_uniform(pipe, 0, uniform_buffer, 0, -1)
        pass.bind_vertex(0, vertex_buffer, 0)
        pass.bind_index(index_buffer, @rhi.IndexType::Uint32, 0)
        pass.draw_indexed(quad_indices.length(), 1)
      },
    )
    dev.end_commands(cmd)
    let px = rt.readback()
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)
    let (inside_x, inside_y) = at_ndc(0.2, 0.2)
    let (outside_x, outside_y) = at_ndc(0.7, 0.7)
    let corner = pixel(px, VERIFY_WIDTH, 2, 2)
    let inside = pixel(px, VERIFY_WIDTH, inside_x, inside_y)
    let outside = pixel(px, VERIFY_WIDTH, outside_x, outside_y)
    let errs = dev.validation_errors()
    let size_ok = px.length() == VERIFY_WIDTH * VERIFY_HEIGHT * 4
    let corner_ok = close_to(corner, (CLEAR_R, CLEAR_G, CLEAR_B), 3)
    let inside_ok = !close_to(inside, (CLEAR_R, CLEAR_G, CLEAR_B), 6)
    let outside_ok = close_to(outside, (CLEAR_R, CLEAR_G, CLEAR_B), 3)
    let ok = size_ok && errs == 0 && corner_ok && inside_ok && outside_ok
    if !ok {
      println(
        "[webgpu/rhi-uniform] FAIL — size_ok=\{size_ok} corner=\{rgb_text(corner)} inside=\{rgb_text(inside)} outside=\{rgb_text(outside)} validation_errors=\{errs}",
      )
      pipe.destroy()
      rt.destroy()
      vertex_buffer.destroy()
      index_buffer.destroy()
      uniform_buffer.destroy()
      dev.destroy()
      return
    }
    println(
      "[webgpu/rhi-uniform] OK — scaled by a uniform buffer (\{VERIFY_WIDTH}x\{VERIFY_HEIGHT}, inside=\{rgb_text(inside)}, outside=\{rgb_text(outside)}, 0 validation errors)",
    )
    if opts.window {
      let sc = @exwin_rhi.open(
        dev,
        opts,
        clear_color=@rhi.ClearColor::rgba(0.1, 0.2, 0.4, 1.0),
      )
      let swap_pipe = sc.create_pipeline_desc(
        @rhi.PipelineDesc::graphics(
          words,
          words,
          vert_entry="vs_main",
          frag_entry="fs_main",
          vertex_layouts=[
            @rhi.VertexBufferLayout::new(
              VERTEX_STRIDE,
              [
                @rhi.VertexAttribute::new(0, @rhi.VertexFormat::Float2, 0),
                @rhi.VertexAttribute::new(1, @rhi.VertexFormat::Float3, 8),
              ],
            ),
          ],
          uniform_slots=1,
          uniform_bindings=[0],
          color_targets=[
            @rhi.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      while @exwin_rhi.next_frame(sc) {
        let frame = sc.begin_frame()
        frame.bind_pipeline(swap_pipe)
        frame.bind_uniform(swap_pipe, 0, uniform_buffer, 0, -1)
        frame.bind_vertex(0, vertex_buffer, 0)
        frame.bind_index(index_buffer, @rhi.IndexType::Uint32, 0)
        frame.draw_indexed(quad_indices.length(), 1)
        sc.end_frame(frame)
      }
      swap_pipe.destroy()
      sc.destroy()
    }
    pipe.destroy()
    rt.destroy()
    vertex_buffer.destroy()
    index_buffer.destroy()
    uniform_buffer.destroy()
    dev.destroy()
  } catch {
    error => println("[webgpu/rhi-uniform] FAIL — \{error}")
  }
}
