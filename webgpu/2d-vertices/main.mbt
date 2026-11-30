// webgpu/2d-vertices — the 2D engine's own shader running on WebGPU.
//
// `laplaceliu/tycho_2d` ships two artifacts of the same GLSL: SPIR-V for Vulkan and
// DX12, WGSL for WebGPU. The WGSL comes from tools/gen-wgsl-shaders.py, which
// rewrites the two constructs WGSL cannot spell:
//
//   * the `vertices` push constant block becomes a uniform block at binding 2,
//     which is exactly the binding `push_constants_floats` writes to;
//   * the combined `sampler2D u_tex` becomes `texture_2d` at binding 0 and
//     `sampler` at binding 1, which is the texture/sampler pairing `bind_texture`
//     assumes.
//
// This example drives that shader directly: a textured quad covering the left half
// of the frame, positioned entirely by the push constant block. The four texels
// must come back in their quadrants, which only holds when the binding numbers, the
// push constant upload and the vertex layout all agree with the generated WGSL.
//
// Headless offscreen verification by default (800x600); `--window` adds the
// interactive swapchain loop. Hosts without libwgpu_native / Dawn report SKIP.

///|
const VERIFY_WIDTH : Int = 800

///|
const VERIFY_HEIGHT : Int = 600

///|
let clear_rgb : (Int, Int, Int) = (25, 51, 102)

///|
/// position (2 floats) + colour (4 floats) + uv (2 floats).
const VERTEX_STRIDE : Int = 32

///|
let quad_vertices : FixedArray[Float] = [
  // Left half of the frame in pixel coordinates, white vertex colours, unit uv.
  (0.0 : Float), (0.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float),
  (0.0 : Float), (0.0 : Float),
  (400.0 : Float), (0.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float),
  (1.0 : Float), (0.0 : Float),
  (400.0 : Float), (600.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float),
  (1.0 : Float), (1.0 : Float),
  (0.0 : Float), (0.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float),
  (0.0 : Float), (0.0 : Float),
  (400.0 : Float), (600.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float),
  (1.0 : Float), (1.0 : Float),
  (0.0 : Float), (600.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float),
  (0.0 : Float), (1.0 : Float),
]

///|
/// 2x2 RGBA8 atlas: red, green / blue, white.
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
  let opts = @exwin.Options::parse("webgpu/2d-vertices")
  try {
    if !@tycho.webgpu_available() {
      println(
        "[webgpu/2d-vertices] SKIP — libwgpu_native / libwebgpu_dawn is not loadable on this host",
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
    // The generated WGSL is the same shader the Vulkan path runs, so the entry
    // points, the texture slot count and the push block size all come from it.
    let vert = @tycho.wgsl_words(@g2d.wgsl_vertices_vert)
    let frag = @tycho.wgsl_words(@g2d.wgsl_vertices_frag)
    let desc = @tycho.PipelineDesc::graphics(
      vert,
      frag,
      vert_entry="main",
      frag_entry="main",
      vertex_layouts=[
        @tycho.VertexBufferLayout::new(
          VERTEX_STRIDE,
          [
            @tycho.VertexAttribute::new(0, @tycho.VertexFormat::Float2, 0),
            @tycho.VertexAttribute::new(1, @tycho.VertexFormat::Float4, 8),
            @tycho.VertexAttribute::new(2, @tycho.VertexFormat::Float2, 24),
          ],
        ),
      ],
      texture_slots=@g2d.wgsl_vertices_texture_slots,
      push_constant_size=@g2d.wgsl_vertices_push_bytes,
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
    // (width, height, 1/width, 1/height) | uv_rect | flags (x = use_texture) | pad
    let push : FixedArray[Float] = [
      (800.0 : Float), (600.0 : Float), (0.00125 : Float), (0.0016666667 : Float),
      (0.0 : Float), (0.0 : Float), (1.0 : Float), (1.0 : Float),
      (1.0 : Float), (0.0 : Float), (0.0 : Float), (0.0 : Float),
      (0.0 : Float), (0.0 : Float), (0.0 : Float), (0.0 : Float),
    ]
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
        pass.bind_vertex(0, vertex_buffer)
        pass.bind_texture(pipe, 0, texture, sampler)
        pass.push_constants_floats(pipe, push)
        pass.draw(6, 1)
      },
    )
    dev.end_commands(cmd)
    let px = rt.readback()
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)
    let tl = pixel(px, VERIFY_WIDTH, 100, 150)
    let tr = pixel(px, VERIFY_WIDTH, 300, 150)
    let bl = pixel(px, VERIFY_WIDTH, 100, 450)
    let br = pixel(px, VERIFY_WIDTH, 300, 450)
    let outside = pixel(px, VERIFY_WIDTH, 600, 300)
    let errs = dev.validation_errors()
    let ok = px.length() == VERIFY_WIDTH * VERIFY_HEIGHT * 4 &&
      errs == 0 &&
      close_to(tl, (255, 0, 0), 4) &&
      close_to(tr, (0, 255, 0), 4) &&
      close_to(bl, (0, 0, 255), 4) &&
      close_to(br, (255, 255, 255), 4) &&
      close_to(outside, clear_rgb, 4)
    if !ok {
      println(
        "[webgpu/2d-vertices] FAIL — tl=\{rgb_text(tl)} tr=\{rgb_text(tr)} bl=\{rgb_text(bl)} br=\{rgb_text(br)} outside=\{rgb_text(outside)} validation_errors=\{errs}",
      )
      pipe.destroy()
      rt.destroy()
      sampler.destroy()
      texture.destroy()
      vertex_buffer.destroy()
      dev.destroy()
      return
    }
    println(
      "[webgpu/2d-vertices] OK — 2d vertices shader from generated WGSL (\{VERIFY_WIDTH}x\{VERIFY_HEIGHT}, tl=\{rgb_text(tl)} tr=\{rgb_text(tr)} bl=\{rgb_text(bl)} br=\{rgb_text(br)}, 0 validation errors)",
    )
    if opts.window {
      let sc = @exwin_rhi.open(
        dev,
        opts,
        clear_color=@tycho.ClearColor::rgba(0.1, 0.2, 0.4, 1.0),
      )
      let swap_pipe = sc.create_pipeline_desc(
        @tycho.PipelineDesc::graphics(
          vert,
          frag,
          vert_entry="main",
          frag_entry="main",
          vertex_layouts=[
            @tycho.VertexBufferLayout::new(
              VERTEX_STRIDE,
              [
                @tycho.VertexAttribute::new(0, @tycho.VertexFormat::Float2, 0),
                @tycho.VertexAttribute::new(1, @tycho.VertexFormat::Float4, 8),
                @tycho.VertexAttribute::new(2, @tycho.VertexFormat::Float2, 24),
              ],
            ),
          ],
          texture_slots=@g2d.wgsl_vertices_texture_slots,
          push_constant_size=@g2d.wgsl_vertices_push_bytes,
          color_targets=[
            @tycho.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      while @exwin_rhi.next_frame(sc) {
        let frame = sc.begin_frame()
        frame.bind_pipeline(swap_pipe)
        frame.bind_vertex(0, vertex_buffer)
        frame.bind_texture(swap_pipe, 0, texture, sampler)
        frame.push_constants_floats(swap_pipe, push)
        frame.draw(6, 1)
        sc.end_frame(frame)
      }
      swap_pipe.destroy()
      sc.destroy()
    }
    pipe.destroy()
    rt.destroy()
    sampler.destroy()
    texture.destroy()
    vertex_buffer.destroy()
    dev.destroy()
  } catch {
    error => println("[webgpu/2d-vertices] FAIL — \{error}")
  }
}
