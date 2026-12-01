// webgpu/rhi-msaa — 4x multisampling and the resolve target on the WebGPU backend.
//
// The same triangle is drawn twice, once at one sample per pixel and once at four.
// Its hypotenuse is a long diagonal, so the two frames must differ in exactly one
// way: with 4x MSAA the edge pixels are a blend of the triangle colour and the
// clear colour, while single sampling can only produce one or the other.
//
// The counts make that a hard assertion rather than a visual impression: the
// single-sampled frame has essentially no blended pixels, the 4x frame has
// hundreds, and the interior and exterior samples agree between the two.
//
// Headless offscreen verification by default (800x600); `--window` adds the
// interactive swapchain loop. Hosts without libwgpu_native / Dawn report SKIP.

///|
let msaa_wgsl : String =
  "@vertex\n" +
  "fn vs_main(@location(0) position : vec2f) -> @builtin(position) vec4f {\n" +
  "  return vec4f(position, 0.0, 1.0);\n" +
  "}\n" +
  "\n" +
  "@fragment\n" +
  "fn fs_main() -> @location(0) vec4f {\n" +
  "  return vec4f(1.0, 0.6, 0.2, 1.0);\n" +
  "}\n"

///|
const VERIFY_WIDTH : Int = 800

///|
const VERIFY_HEIGHT : Int = 600

///|
/// 0.1/0.2/0.4 as RGBA8, the colour every edge pixel blends towards.
let clear_rgb : (Int, Int, Int) = (25, 51, 102)

///|
/// 1.0/0.6/0.2 as RGBA8.
let triangle_rgb : (Int, Int, Int) = (255, 153, 51)

///|
let triangle_vertices : FixedArray[Float] = [
  (-1.0 : Float), (-1.0 : Float), (1.0 : Float), (-1.0 : Float), (-1.0 : Float), (1.0 : Float),
]

///|
/// What one frame of the shared scene produced.
struct MsaaFrame {
  /// Pixels that are neither the clear colour nor the triangle colour: the
  /// coverage gradient along the hypotenuse.
  blended : Int
  /// A sample well inside the triangle.
  inside : (Int, Int, Int)
  /// A sample well outside it.
  outside : (Int, Int, Int)
  pixels : FixedArray[Byte]
}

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
fn count_blended(px : FixedArray[Byte]) -> Int {
  let mut blended = 0
  let mut i = 0
  while i + 3 < px.length() {
    let c = (px[i].to_int(), px[i + 1].to_int(), px[i + 2].to_int())
    if !close_to(c, clear_rgb, 8) && !close_to(c, triangle_rgb, 8) {
      blended = blended + 1
    }
    i = i + 4
  }
  blended
}

///|
/// Draws the shared triangle into a target with `samples` per pixel and resolves it
/// back to a readable image.
fn msaa_frame(
  dev : @rhi.Device,
  words : FixedArray[UInt32],
  samples : @rhi.SampleCount,
) -> MsaaFrame raise @rhi.RhiError {
  let color = dev.create_render_target(
    VERIFY_WIDTH,
    VERIFY_HEIGHT,
    @rhi.TextureFormat::RGBA8,
    samples,
  )
  // A multisampled attachment cannot be read back, so the 4x frame resolves into a
  // single-sampled image first. At 1x the colour target already is that image.
  let resolved = match samples {
    @rhi.SampleCount::X4 =>
      Some(
        dev.create_render_target(VERIFY_WIDTH, VERIFY_HEIGHT, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1),
      )
    @rhi.SampleCount::X1 => None
  }
  let vertex_buffer = dev.create_buffer_with(
    triangle_vertices.length() * 4,
    @rhi.BufferKind::Vertex, @rhi.MemoryLocation::CpuToGpu)
  vertex_buffer.upload_floats(triangle_vertices, 0, -1)
  let pipe = dev.create_graphics_pipeline(
    @rhi.PipelineDesc::graphics(
      words,
      words,
      vert_entry="vs_main",
      frag_entry="fs_main",
      vertex_layouts=[
        @rhi.VertexBufferLayout::new(
          8,
          [@rhi.VertexAttribute::new(0, @rhi.VertexFormat::Float2, 0)],
        ),
      ],
      raster=@rhi.RasterState::new(samples~),
      color_targets=[
        @rhi.ColorTargetState::new(format=@rhi.TextureFormat::RGBA8),
      ],
    ),
  )
  let clear = @rhi.ClearColor::rgba(0.1, 0.2, 0.4, 1.0)
  let cmd = dev.begin_commands()
  cmd.render_pass(
    [
      match resolved {
        Some(target) =>
          @rhi.RenderTargetDesc::new(color.id(),
            clear_color=clear,
            resolve_texture=target.id(),
          )
        None => @rhi.RenderTargetDesc::new(color.id(), clear_color=clear)
      },
    ],
    fn(pass : @rhi.RenderPass) {
      pass.bind_pipeline(pipe)
      pass.bind_vertex(0, vertex_buffer, 0)
      pass.draw(3, 1)
    },
  )
  dev.end_commands(cmd)
  let px = match resolved {
    Some(target) => target.readback()
    None => color.readback()
  }
  let (in_x, in_y) = at_ndc(-0.5, -0.5)
  let (out_x, out_y) = at_ndc(0.5, 0.5)
  let frame = {
    blended: count_blended(px),
    inside: pixel(px, VERIFY_WIDTH, in_x, in_y),
    outside: pixel(px, VERIFY_WIDTH, out_x, out_y),
    pixels: px,
  }
  pipe.destroy()
  vertex_buffer.destroy()
  match resolved {
    Some(target) => target.destroy()
    None => ()
  }
  color.destroy()
  frame
}

///|
fn main {
  let opts = @exwin.Options::parse("webgpu/rhi-msaa")
  try {
    if !@wgpu.available() {
      println("[webgpu/rhi-msaa] SKIP — libwgpu_native / libwebgpu_dawn is not loadable on this host")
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
    let words = @wgpu.wgsl_words(msaa_wgsl)
    let single = msaa_frame(dev, words, @rhi.SampleCount::X1)
    let multi = msaa_frame(dev, words, @rhi.SampleCount::X4)
    let errs = dev.validation_errors()
    // 4x coverage turns the hard single-sampled edge into a ~1000 pixel gradient;
    // single sampling can produce none of it.
    let ok = errs == 0 &&
      single.blended < 20 &&
      multi.blended > 200 &&
      close_to(single.inside, triangle_rgb, 2) &&
      close_to(multi.inside, triangle_rgb, 2) &&
      close_to(single.outside, clear_rgb, 2) &&
      close_to(multi.outside, clear_rgb, 2)
    if !ok {
      println(
        "[webgpu/rhi-msaa] FAIL — 1x blended=\{single.blended} 4x blended=\{multi.blended} " +
        "1x inside=\{rgb_text(single.inside)} 4x inside=\{rgb_text(multi.inside)} " +
        "1x outside=\{rgb_text(single.outside)} 4x outside=\{rgb_text(multi.outside)} " +
        "validation_errors=\{errs}",
      )
      dev.destroy()
      return
    }
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, multi.pixels)
    println(
      "[webgpu/rhi-msaa] OK — 4x resolved \{multi.blended} blended edge pixels against \{single.blended} at 1x (\{VERIFY_WIDTH}x\{VERIFY_HEIGHT}, inside=\{rgb_text(multi.inside)}, 0 validation errors)",
    )
    if opts.window {
      let sc = @exwin_rhi.open(
        dev,
        opts,
        clear_color=@rhi.ClearColor::rgba(0.1, 0.2, 0.4, 1.0),
      )
      let vertex_buffer = dev.create_buffer_with(
        triangle_vertices.length() * 4,
        @rhi.BufferKind::Vertex, @rhi.MemoryLocation::CpuToGpu)
      vertex_buffer.upload_floats(triangle_vertices, 0, -1)
      let swap_pipe = sc.create_pipeline_desc(
        @rhi.PipelineDesc::graphics(
          words,
          words,
          vert_entry="vs_main",
          frag_entry="fs_main",
          vertex_layouts=[
            @rhi.VertexBufferLayout::new(
              8,
              [@rhi.VertexAttribute::new(0, @rhi.VertexFormat::Float2, 0)],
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
        frame.draw(3, 1)
        sc.end_frame(frame)
      }
      swap_pipe.destroy()
      vertex_buffer.destroy()
      sc.destroy()
    }
    dev.destroy()
  } catch {
    error => println("[webgpu/rhi-msaa] FAIL — \{error}")
  }
}
