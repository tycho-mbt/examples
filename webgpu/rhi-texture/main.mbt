// webgpu/rhi-texture — sampled textures through the Tycho RHI on WebGPU.
//
// A 2x2 RGBA8 texture is uploaded and drawn over a full-screen quad with a
// nearest/clamp sampler. WGSL keeps textures and samplers in separate bindings,
// so the RHI pairs the RHI texture slot with `texture_bindings[slot]` plus its
// sampler table at `texture_bindings[slot] + texture_slots`.
//
// The four quadrants of the verified frame must come back as the four texels,
// which only holds when the upload, the sampler and the binding numbers all
// line up.
//
// Headless offscreen verification by default (800x600); `--window` adds the
// interactive swapchain loop. Hosts without libwgpu_native / Dawn report SKIP.

///|
let texture_wgsl : String =
  "struct VOut {\n" +
  "  @builtin(position) pos : vec4f,\n" +
  "  @location(0) uv : vec2f,\n" +
  "};\n" +
  "\n" +
  "@group(0) @binding(0) var tex : texture_2d<f32>;\n" +
  "@group(0) @binding(1) var samp : sampler;\n" +
  "\n" +
  "@vertex\n" +
  "fn vs_main(@location(0) position : vec2f) -> VOut {\n" +
  "  var out : VOut;\n" +
  "  out.pos = vec4f(position, 0.0, 1.0);\n" +
  "  // NDC y points up while texture rows start at the top, so v is flipped.\n" +
  "  out.uv = vec2f(position.x * 0.5 + 0.5, 0.5 - position.y * 0.5);\n" +
  "  return out;\n" +
  "}\n" +
  "\n" +
  "@fragment\n" +
  "fn fs_main(input : VOut) -> @location(0) vec4f {\n" +
  "  return textureSample(tex, samp, input.uv);\n" +
  "}\n"

///|
/// The verified frame is always 800x600; `--size` only moves the window.
const VERIFY_WIDTH : Int = 800

///|
const VERIFY_HEIGHT : Int = 600

///|
const VERTEX_STRIDE : Int = 8

///|
/// Two triangles covering the whole viewport.
let quad_vertices : FixedArray[Float] = [
  (-1.0 : Float), (-1.0 : Float),
  (1.0 : Float), (-1.0 : Float),
  (1.0 : Float), (1.0 : Float),
  (-1.0 : Float), (-1.0 : Float),
  (1.0 : Float), (1.0 : Float),
  (-1.0 : Float), (1.0 : Float),
]

///|
/// 2x2 RGBA8: red, green / blue, white.
let texels : Bytes = b"\xFF\x00\x00\xFF\x00\xFF\x00\xFF\x00\x00\xFF\xFF\xFF\xFF\xFF\xFF"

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
  let opts = @exwin.Options::parse("webgpu/rhi-texture")
  try {
    if !@tycho.webgpu_available() {
      println(
        "[webgpu/rhi-texture] SKIP — libwgpu_native / libwebgpu_dawn is not loadable on this host",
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
      quad_vertices.length() * 4,
      @tycho.BufferKind::Vertex,
    )
    vertex_buffer.upload_floats(quad_vertices)
    let texture = dev.create_texture_desc(
      @tycho.TextureDesc::new(
        2,
        2,
        @tycho.TextureFormat::RGBA8,
        usage=@tycho.TextureUsage::sampled().combine(@tycho.TextureUsage::copy_dst()),
      ),
      data=texels,
    )
    let sampler = dev.create_sampler_desc(
      @tycho.SamplerDesc::new(
        mag=@tycho.Filter::Nearest,
        min=@tycho.Filter::Nearest,
        mipmap=@tycho.Filter::Nearest,
        address=@tycho.AddressMode::ClampToEdge,
      ),
    )
    let words = @tycho.wgsl_words(texture_wgsl)
    let desc = @tycho.PipelineDesc::graphics(
      words,
      words,
      vert_entry="vs_main",
      frag_entry="fs_main",
      vertex_layouts=[
        @tycho.VertexBufferLayout::new(
          VERTEX_STRIDE,
          [@tycho.VertexAttribute::new(0, @tycho.VertexFormat::Float2, 0)],
        ),
      ],
      texture_slots=1,
      texture_bindings=[0],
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
      [@tycho.RenderTargetDesc::new(rt)],
      fn(pass : @tycho.RenderPass) {
        pass.bind_pipeline(pipe)
        pass.bind_texture(pipe, 0, texture, sampler)
        pass.bind_vertex(0, vertex_buffer)
        pass.draw(quad_vertices.length() / 2, 1)
      },
    )
    dev.end_commands(cmd)
    let px = rt.readback()
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)
    let (tl_x, tl_y) = at_ndc(-0.5, 0.5)
    let (tr_x, tr_y) = at_ndc(0.5, 0.5)
    let (bl_x, bl_y) = at_ndc(-0.5, -0.5)
    let (br_x, br_y) = at_ndc(0.5, -0.5)
    let top_left = pixel(px, VERIFY_WIDTH, tl_x, tl_y)
    let top_right = pixel(px, VERIFY_WIDTH, tr_x, tr_y)
    let bottom_left = pixel(px, VERIFY_WIDTH, bl_x, bl_y)
    let bottom_right = pixel(px, VERIFY_WIDTH, br_x, br_y)
    let errs = dev.validation_errors()
    let size_ok = px.length() == VERIFY_WIDTH * VERIFY_HEIGHT * 4
    let quadrants_ok = close_to(top_left, (255, 0, 0), 2) &&
      close_to(top_right, (0, 255, 0), 2) &&
      close_to(bottom_left, (0, 0, 255), 2) &&
      close_to(bottom_right, (255, 255, 255), 2)
    let ok = size_ok && errs == 0 && quadrants_ok
    if !ok {
      println(
        "[webgpu/rhi-texture] FAIL — size_ok=\{size_ok} tl=\{rgb_text(top_left)} tr=\{rgb_text(top_right)} bl=\{rgb_text(bottom_left)} br=\{rgb_text(bottom_right)} validation_errors=\{errs}",
      )
      pipe.destroy()
      rt.destroy()
      vertex_buffer.destroy()
      texture.destroy()
      sampler.destroy()
      dev.destroy()
      return
    }
    println(
      "[webgpu/rhi-texture] OK — sampled a 2x2 texture over the viewport (\{VERIFY_WIDTH}x\{VERIFY_HEIGHT}, tl=\{rgb_text(top_left)} tr=\{rgb_text(top_right)} bl=\{rgb_text(bottom_left)} br=\{rgb_text(bottom_right)}, 0 validation errors)",
    )
    if opts.window {
      let sc = @exwin_rhi.open(dev, opts)
      let swap_pipe = sc.create_pipeline_desc(
        @tycho.PipelineDesc::graphics(
          words,
          words,
          vert_entry="vs_main",
          frag_entry="fs_main",
          vertex_layouts=[
            @tycho.VertexBufferLayout::new(
              VERTEX_STRIDE,
              [@tycho.VertexAttribute::new(0, @tycho.VertexFormat::Float2, 0)],
            ),
          ],
          texture_slots=1,
          texture_bindings=[0],
          color_targets=[
            @tycho.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      while @exwin_rhi.next_frame(sc) {
        let frame = sc.begin_frame()
        frame.bind_pipeline(swap_pipe)
        frame.bind_texture(swap_pipe, 0, texture, sampler)
        frame.bind_vertex(0, vertex_buffer)
        frame.draw(quad_vertices.length() / 2, 1)
        sc.end_frame(frame)
      }
      swap_pipe.destroy()
      sc.destroy()
    }
    pipe.destroy()
    rt.destroy()
    vertex_buffer.destroy()
    texture.destroy()
    sampler.destroy()
    dev.destroy()
  } catch {
    error => println("[webgpu/rhi-texture] FAIL — \{error}")
  }
}
