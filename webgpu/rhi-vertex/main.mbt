// webgpu/rhi-vertex — vertex and index buffers through the Tycho RHI on WebGPU.
//
// Proves the buffer path: the vertex data is uploaded into a `BufferKind::Vertex`
// buffer, the indices into a `BufferUsage::index()` buffer, the pipeline declares
// an interleaved vertex layout (position `vec2f` at offset 0, colour `vec3f` at
// offset 8), and the frame is drawn with `draw_indexed`.
//
// Headless offscreen verification by default (800x600); `--window` adds the
// interactive swapchain loop after the checks ran. Hosts without libwgpu_native /
// Dawn report SKIP.

///|
let quad_wgsl : String =
  "struct VOut {\n" +
  "  @builtin(position) pos : vec4f,\n" +
  "  @location(0) color : vec3f,\n" +
  "};\n" +
  "\n" +
  "@vertex\n" +
  "fn vs_main(@location(0) position : vec2f, @location(1) color : vec3f) -> VOut {\n" +
  "  var out : VOut;\n" +
  "  out.pos = vec4f(position, 0.0, 1.0);\n" +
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
/// Interleaved `vec2f` position + `vec3f` colour, so the stride is 20 bytes.
const VERTEX_STRIDE : Int = 20

///|
/// Four corners of a quad, counter-clockwise: red, green, blue, yellow.
let quad_vertices : FixedArray[Float] = [
  (-0.8 : Float), (-0.8 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (0.8 : Float), (-0.8 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
  (0.8 : Float), (0.8 : Float), (0.0 : Float), (0.0 : Float), (1.0 : Float),
  (-0.8 : Float), (0.8 : Float), (1.0 : Float), (1.0 : Float), (0.0 : Float),
]

///|
/// Two triangles over the four vertices, as 32-bit indices.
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
/// Maps normalised device coordinates to the pixel coordinates of the readback,
/// where y points down.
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
  let opts = @exwin.Options::parse("webgpu/rhi-vertex")
  try {
    if !@wgpu.available() {
      println(
        "[webgpu/rhi-vertex] SKIP — libwgpu_native / libwebgpu_dawn is not loadable on this host",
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
    let vertex_bytes = quad_vertices.length() * 4
    let vertex_buffer = dev.create_buffer_with(vertex_bytes, @rhi.BufferKind::Vertex, @rhi.MemoryLocation::CpuToGpu)
    vertex_buffer.upload_floats(quad_vertices, 0, -1)
    let index_bytes = quad_indices.length() * 4
    let index_buffer = dev.create_buffer_usage(
      index_bytes,
      @rhi.BufferUsage::index(), @rhi.MemoryLocation::CpuToGpu)
    index_buffer.upload_uint32(quad_indices, 0, -1)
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
        pass.bind_vertex(0, vertex_buffer, 0)
        pass.bind_index(index_buffer, @rhi.IndexType::Uint32, 0)
        pass.draw_indexed(quad_indices.length(), 1)
      },
    )
    dev.end_commands(cmd)
    let px = rt.readback()
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)
    let (left_x, left_y) = at_ndc(-0.4, -0.4)
    let (right_x, right_y) = at_ndc(0.4, 0.4)
    let corner = pixel(px, VERIFY_WIDTH, 2, 2)
    let left = pixel(px, VERIFY_WIDTH, left_x, left_y)
    let right = pixel(px, VERIFY_WIDTH, right_x, right_y)
    let (lr, _, lb) = left
    let (rr, _, rb) = right
    let errs = dev.validation_errors()
    let size_ok = px.length() == VERIFY_WIDTH * VERIFY_HEIGHT * 4
    let corner_ok = close_to(corner, (CLEAR_R, CLEAR_G, CLEAR_B), 3)
    // The quad is split along the v0-v2 diagonal: the lower-left half leans red
    // (vertex 0), the upper-right half leans blue (vertex 2).
    let left_ok = lr > lb + 40
    let right_ok = rb > rr + 40
    let ok = size_ok && errs == 0 && corner_ok && left_ok && right_ok
    if !ok {
      println(
        "[webgpu/rhi-vertex] FAIL — size_ok=\{size_ok} corner=\{rgb_text(corner)} left=\{rgb_text(left)} right=\{rgb_text(right)} validation_errors=\{errs}",
      )
      pipe.destroy()
      rt.destroy()
      vertex_buffer.destroy()
      index_buffer.destroy()
      dev.destroy()
      return
    }
    println(
      "[webgpu/rhi-vertex] OK — indexed quad from vertex/index buffers (\{VERIFY_WIDTH}x\{VERIFY_HEIGHT}, left=\{rgb_text(left)}, right=\{rgb_text(right)}, 0 validation errors)",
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
          color_targets=[
            @rhi.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      while @exwin_rhi.next_frame(sc) {
        let frame = sc.begin_frame()
        frame.bind_pipeline(swap_pipe)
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
    dev.destroy()
  } catch {
    error => println("[webgpu/rhi-vertex] FAIL — \{error}")
  }
}
