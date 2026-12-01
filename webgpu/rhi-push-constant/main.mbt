// webgpu/rhi-push-constant — push constants on the WebGPU backend.
//
// WebGPU has no push constants, so the backend stands them in with a small
// uniform buffer bound at the highest binding of group 0 that no declared slot
// uses. This example declares that block as `@group(0) @binding(0)` (there are
// no uniform or texture slots, so the push block lands on binding 0) and draws
// the same quad twice with different blocks.
//
// The two draws only land in opposite corners when each push constant block
// reaches its own draw, so the four samples below fail if the blocks leak
// between draws or never arrive at all.
//
// Headless offscreen verification by default (800x600); `--window` adds the
// interactive swapchain loop. Hosts without libwgpu_native / Dawn report SKIP.

///|
let push_wgsl : String =
  "struct VOut {\n" +
  "  @builtin(position) pos : vec4f,\n" +
  "  @location(0) color : vec3f,\n" +
  "};\n" +
  "\n" +
  "// Stands in for the push constant block: xy = offset, z = scale.\n" +
  "@group(0) @binding(0) var<uniform> params : vec4f;\n" +
  "\n" +
  "@vertex\n" +
  "fn vs_main(@location(0) position : vec2f, @location(1) color : vec3f) -> VOut {\n" +
  "  var out : VOut;\n" +
  "  out.pos = vec4f(position * params.z + params.xy, 0.0, 1.0);\n" +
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
/// Each draw shrinks the unit quad to this half-extent and moves it.
const QUAD_SCALE : Float = 0.3

///|
let quad_vertices : FixedArray[Float] = [
  (-1.0 : Float), (-1.0 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (1.0 : Float), (-1.0 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
  (1.0 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float), (1.0 : Float),
  (-1.0 : Float), (-1.0 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (1.0 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float), (1.0 : Float),
  (-1.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float), (0.0 : Float),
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
  let opts = @exwin.Options::parse("webgpu/rhi-push-constant")
  try {
    if !@wgpu.available() {
      println(
        "[webgpu/rhi-push-constant] SKIP — libwgpu_native / libwebgpu_dawn is not loadable on this host",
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
    let words = @wgpu.wgsl_words(push_wgsl)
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
      push_constant_size=16,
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
        // Lower-left corner, then upper-right: the same geometry, different
        // push constants.
        pass.push_constants_floats(pipe, [
          (-0.5 : Float), (-0.5 : Float), QUAD_SCALE, (0.0 : Float),
        ], 0)
        pass.draw(6, 1)
        pass.push_constants_floats(pipe, [
          (0.5 : Float), (0.5 : Float), QUAD_SCALE, (0.0 : Float),
        ], 0)
        pass.draw(6, 1)
      },
    )
    dev.end_commands(cmd)
    let px = rt.readback()
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)
    let (ll_x, ll_y) = at_ndc(-0.5, -0.5)
    let (ur_x, ur_y) = at_ndc(0.5, 0.5)
    let (ul_x, ul_y) = at_ndc(-0.5, 0.5)
    let (lr_x, lr_y) = at_ndc(0.5, -0.5)
    let lower_left = pixel(px, VERIFY_WIDTH, ll_x, ll_y)
    let upper_right = pixel(px, VERIFY_WIDTH, ur_x, ur_y)
    let upper_left = pixel(px, VERIFY_WIDTH, ul_x, ul_y)
    let lower_right = pixel(px, VERIFY_WIDTH, lr_x, lr_y)
    let errs = dev.validation_errors()
    let size_ok = px.length() == VERIFY_WIDTH * VERIFY_HEIGHT * 4
    let clear = (CLEAR_R, CLEAR_G, CLEAR_B)
    let covered = fn(c : (Int, Int, Int)) -> Bool {
      !close_to(c, clear, 6)
    }
    let layout_ok = covered(lower_left) &&
      covered(upper_right) &&
      close_to(upper_left, clear, 3) &&
      close_to(lower_right, clear, 3)
    let ok = size_ok && errs == 0 && layout_ok
    if !ok {
      println(
        "[webgpu/rhi-push-constant] FAIL — size_ok=\{size_ok} ll=\{rgb_text(lower_left)} ur=\{rgb_text(upper_right)} ul=\{rgb_text(upper_left)} lr=\{rgb_text(lower_right)} validation_errors=\{errs}",
      )
      pipe.destroy()
      rt.destroy()
      vertex_buffer.destroy()
      dev.destroy()
      return
    }
    println(
      "[webgpu/rhi-push-constant] OK — two draws from two push constant blocks (\{VERIFY_WIDTH}x\{VERIFY_HEIGHT}, ll=\{rgb_text(lower_left)} ur=\{rgb_text(upper_right)}, 0 validation errors)",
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
          push_constant_size=16,
          color_targets=[
            @rhi.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      while @exwin_rhi.next_frame(sc) {
        let frame = sc.begin_frame()
        frame.bind_pipeline(swap_pipe)
        frame.bind_vertex(0, vertex_buffer, 0)
        frame.push_constants_floats(swap_pipe, [
          (-0.5 : Float), (-0.5 : Float), QUAD_SCALE, (0.0 : Float),
        ], 0)
        frame.draw(6, 1)
        frame.push_constants_floats(swap_pipe, [
          (0.5 : Float), (0.5 : Float), QUAD_SCALE, (0.0 : Float),
        ], 0)
        frame.draw(6, 1)
        sc.end_frame(frame)
      }
      swap_pipe.destroy()
      sc.destroy()
    }
    pipe.destroy()
    rt.destroy()
    vertex_buffer.destroy()
    dev.destroy()
  } catch {
    error => println("[webgpu/rhi-push-constant] FAIL — \{error}")
  }
}
