// webgpu/rhi-depth — depth attachment and the depth test on the WebGPU backend.
//
// Two quads overlap in the middle. The near one (z = 0.25, red) is drawn first,
// then the far one (z = 0.75, green). With a Depth32F attachment and
// compare=Less, the far quad's fragments inside the overlap fail the test and are
// discarded, so the overlap stays red. Without a working depth path the far quad
// would paint over the near one and the overlap would turn green — which is
// exactly what the centre sample checks.
//
// Headless offscreen verification by default (800x600); `--window` adds the
// interactive swapchain loop. Hosts without libwgpu_native / Dawn report SKIP.

///|
let depth_wgsl : String =
  "struct VOut {\n" +
  "  @builtin(position) pos : vec4f,\n" +
  "  @location(0) color : vec3f,\n" +
  "};\n" +
  "\n" +
  "@vertex\n" +
  "fn vs_main(@location(0) position : vec3f, @location(1) color : vec3f) -> VOut {\n" +
  "  var out : VOut;\n" +
  "  out.pos = vec4f(position, 1.0);\n" +
  "  out.color = color;\n" +
  "  return out;\n" +
  "}\n" +
  "\n" +
  "@fragment\n" +
  "fn fs_main(input : VOut) -> @location(0) vec4f {\n" +
  "  return vec4f(input.color, 1.0);\n" +
  "}\n"

///|
const VERIFY_WIDTH : Int = 800

///|
const VERIFY_HEIGHT : Int = 600

///|
const CLEAR_R : Int = 25

///|
const CLEAR_G : Int = 51

///|
const CLEAR_B : Int = 102

///|
/// position (3 floats) + colour (3 floats).
const VERTEX_STRIDE : Int = 24

///|
const VERTEX_BYTES : Int = 6

///|
let depth_vertices : FixedArray[Float] = [
  // Near quad: x in [-1.0, 0.2], y in [-0.6, 0.6], red, z = 0.25.
  (-1.0 : Float), (-0.6 : Float), (0.25 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (0.2 : Float), (-0.6 : Float), (0.25 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (0.2 : Float), (0.6 : Float), (0.25 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (-1.0 : Float), (-0.6 : Float), (0.25 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (0.2 : Float), (0.6 : Float), (0.25 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  (-1.0 : Float), (0.6 : Float), (0.25 : Float), (1.0 : Float), (0.0 : Float), (0.0 : Float),
  // Far quad: x in [-0.2, 1.0], y in [-0.6, 0.6], green, z = 0.75.
  (-0.2 : Float), (-0.6 : Float), (0.75 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
  (1.0 : Float), (-0.6 : Float), (0.75 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
  (1.0 : Float), (0.6 : Float), (0.75 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
  (-0.2 : Float), (-0.6 : Float), (0.75 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
  (1.0 : Float), (0.6 : Float), (0.75 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
  (-0.2 : Float), (0.6 : Float), (0.75 : Float), (0.0 : Float), (1.0 : Float), (0.0 : Float),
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
fn at_ndc(ndc_x : Float) -> Int {
  ((ndc_x.to_double() * 0.5 + 0.5) * VERIFY_WIDTH.to_double()).to_int()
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
  let opts = @exwin.Options::parse("webgpu/rhi-depth")
  try {
    if !@tycho.webgpu_available() {
      println(
        "[webgpu/rhi-depth] SKIP — libwgpu_native / libwebgpu_dawn is not loadable on this host",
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
    let vertex_buffer = dev.create_buffer_with(
      depth_vertices.length() * 4,
      @tycho.BufferKind::Vertex,
    )
    vertex_buffer.upload_floats(depth_vertices)
    let words = @tycho.wgsl_words(depth_wgsl)
    let desc = @tycho.PipelineDesc::graphics(
      words,
      words,
      vert_entry="vs_main",
      frag_entry="fs_main",
      vertex_layouts=[
        @tycho.VertexBufferLayout::new(
          VERTEX_STRIDE,
          [
            @tycho.VertexAttribute::new(0, @tycho.VertexFormat::Float3, 0),
            @tycho.VertexAttribute::new(1, @tycho.VertexFormat::Float3, 12),
          ],
        ),
      ],
      depth_stencil=@tycho.DepthStencilState::new(
        depth_test=true,
        write=true,
        compare=@tycho.CompareOp::Less,
        format=@tycho.TextureFormat::Depth32F,
      ),
      color_targets=[
        @tycho.ColorTargetState::new(format=@tycho.TextureFormat::RGBA8),
      ],
    )
    let rt = dev.create_render_target(
      VERIFY_WIDTH,
      VERIFY_HEIGHT,
      @tycho.TextureFormat::RGBA8,
    )
    let depth = dev.create_texture_desc(
      @tycho.TextureDesc::new(
        VERIFY_WIDTH,
        VERIFY_HEIGHT,
        @tycho.TextureFormat::Depth32F,
        usage=@tycho.TextureUsage::render_attachment(),
      ),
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
      depth=@tycho.DepthTargetDesc::new(depth, clear_depth=(1.0 : Float)),
      fn(pass : @tycho.RenderPass) {
        pass.bind_pipeline(pipe)
        // Near first, far second: the far quad only stays out of the overlap when
        // the depth test actually rejects it.
        pass.bind_vertex(0, vertex_buffer)
        pass.draw(VERTEX_BYTES, 1)
        pass.bind_vertex(0, vertex_buffer, offset=VERTEX_BYTES * VERTEX_STRIDE)
        pass.draw(VERTEX_BYTES, 1)
      },
    )
    dev.end_commands(cmd)
    let px = rt.readback()
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)
    let y = VERIFY_HEIGHT / 2
    let left = pixel(px, VERIFY_WIDTH, at_ndc(-0.6), y)
    let right = pixel(px, VERIFY_WIDTH, at_ndc(0.6), y)
    let overlap = pixel(px, VERIFY_WIDTH, at_ndc(0.0), y)
    let background = pixel(px, VERIFY_WIDTH, at_ndc(0.0), 20)
    let errs = dev.validation_errors()
    let size_ok = px.length() == VERIFY_WIDTH * VERIFY_HEIGHT * 4
    let red = (255, 0, 0)
    let green = (0, 255, 0)
    let clear = (CLEAR_R, CLEAR_G, CLEAR_B)
    let ok = size_ok &&
      errs == 0 &&
      close_to(left, red, 4) &&
      close_to(right, green, 4) &&
      close_to(overlap, red, 4) &&
      close_to(background, clear, 3)
    if !ok {
      println(
        "[webgpu/rhi-depth] FAIL — size_ok=\{size_ok} left=\{rgb_text(left)} right=\{rgb_text(right)} overlap=\{rgb_text(overlap)} background=\{rgb_text(background)} validation_errors=\{errs}",
      )
      pipe.destroy()
      depth.destroy()
      rt.destroy()
      vertex_buffer.destroy()
      dev.destroy()
      return
    }
    println(
      "[webgpu/rhi-depth] OK — depth test rejected the far quad (\{VERIFY_WIDTH}x\{VERIFY_HEIGHT}, left=\{rgb_text(left)} right=\{rgb_text(right)} overlap=\{rgb_text(overlap)}, 0 validation errors)",
    )
    if opts.window {
      let sc = @exwin_rhi.open(
        dev,
        opts,
        depth=true,
        depth_format=@tycho.TextureFormat::Depth32F,
        clear_color=@tycho.ClearColor::rgba(0.1, 0.2, 0.4, 1.0),
      )
      let swap_pipe = sc.create_pipeline_desc(
        @tycho.PipelineDesc::graphics(
          words,
          words,
          vert_entry="vs_main",
          frag_entry="fs_main",
          vertex_layouts=[
            @tycho.VertexBufferLayout::new(
              VERTEX_STRIDE,
              [
                @tycho.VertexAttribute::new(0, @tycho.VertexFormat::Float3, 0),
                @tycho.VertexAttribute::new(1, @tycho.VertexFormat::Float3, 12),
              ],
            ),
          ],
          depth_stencil=@tycho.DepthStencilState::new(
            depth_test=true,
            write=true,
            compare=@tycho.CompareOp::Less,
            format=@tycho.TextureFormat::Depth32F,
          ),
          color_targets=[
            @tycho.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      while @exwin_rhi.next_frame(sc) {
        let frame = sc.begin_frame()
        frame.bind_pipeline(swap_pipe)
        frame.bind_vertex(0, vertex_buffer)
        frame.draw(VERTEX_BYTES, 1)
        frame.bind_vertex(0, vertex_buffer, offset=VERTEX_BYTES * VERTEX_STRIDE)
        frame.draw(VERTEX_BYTES, 1)
        sc.end_frame(frame)
      }
      swap_pipe.destroy()
      sc.destroy()
    }
    pipe.destroy()
    depth.destroy()
    rt.destroy()
    vertex_buffer.destroy()
    dev.destroy()
  } catch {
    error => println("[webgpu/rhi-depth] FAIL — \{error}")
  }
}
