// rhi/push-constant — Cross-backend RHI push constants (Vulkan / DX12 / WebGPU-native / WebGPU-JS).
//
// Absorbs the former `webgpu/rhi-push-constant`: draws the same quad twice in
// opposite corners using two distinct push-constant blocks (native push
// constants on Vulkan/DX12, emulated uniform slot on WebGPU).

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
const VERTEX_STRIDE : Int = 20

///|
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
fn at_ndc(ndc_x : Float, ndc_y : Float) -> (Int, Int) {
  let x = ((ndc_x.to_double() * 0.5 + 0.5) * VERIFY_WIDTH.to_double()).to_int()
  let y = ((0.5 - ndc_y.to_double() * 0.5) * VERIFY_HEIGHT.to_double()).to_int()
  (x, y)
}

///|
pub async fn run() -> Unit {
  let opts = @exwin.Options::parse("rhi/push-constant")
  try {
    let dev = @exwin_rhi.open_device(opts)
    let (vert, frag, vs_entry, fs_entry) = @exwin_rhi.select_shaders(
      dev, spv_vert, spv_frag, wgsl_source, dxil_vert~, dxil_frag~, msl_vert~, msl_frag~,
    )
    let vbuf = dev.create_buffer_with(
      quad_vertices.length() * 4,
      @rhi.BufferKind::Vertex,
      @rhi.MemoryLocation::CpuToGpu,
    )
    vbuf.upload_floats(quad_vertices, 0, -1)

    let layouts = [
      @rhi.VertexBufferLayout::new(
        VERTEX_STRIDE,
        [
          @rhi.VertexAttribute::new(0, @rhi.VertexFormat::Float2, 0),
          @rhi.VertexAttribute::new(1, @rhi.VertexFormat::Float3, 8),
        ],
      ),
    ]
    let clear = @rhi.ClearColor::rgba(0.1, 0.2, 0.4, 1.0)
    let rt = dev.create_render_target(
      VERIFY_WIDTH,
      VERIFY_HEIGHT,
      @rhi.TextureFormat::RGBA8,
      @rhi.SampleCount::X1,
    )
    let pipe = dev.create_graphics_pipeline(
      @rhi.PipelineDesc::graphics(
        vert,
        frag,
        vert_entry=vs_entry,
        frag_entry=fs_entry,
        vertex_layouts=layouts,
        push_constant_size=16,
        color_targets=[
          @rhi.ColorTargetState::new(format=@rhi.TextureFormat::RGBA8),
        ],
      ),
    )
    let push_bl : FixedArray[Float] = [(-0.5 : Float), (-0.5 : Float), QUAD_SCALE, (0.0 : Float)]
    let push_tr : FixedArray[Float] = [(0.5 : Float), (0.5 : Float), QUAD_SCALE, (0.0 : Float)]

    let cmd = dev.begin_commands()
    cmd.render_pass(
      [@rhi.RenderTargetDesc::new(rt.id(), clear_color=clear)],
      fn(pass) {
        pass.bind_pipeline(pipe)
        pass.bind_vertex(0, vbuf, 0)
        pass.push_constants_floats(pipe, push_bl, 0)
        pass.draw(6, 1)
        pass.push_constants_floats(pipe, push_tr, 0)
        pass.draw(6, 1)
      },
    )
    dev.end_commands(cmd)
    let px = @exwin_rhi.read_texture(rt)
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)

    let (bl_x, bl_y) = at_ndc(-0.5, -0.5)
    let (tr_x, tr_y) = at_ndc(0.5, 0.5)
    let (tl_x, tl_y) = at_ndc(-0.5, 0.5)
    let (br_x, br_y) = at_ndc(0.5, -0.5)
    let bl = @exwin.pixel_rgb(px, VERIFY_WIDTH, bl_x, bl_y)
    let tr = @exwin.pixel_rgb(px, VERIFY_WIDTH, tr_x, tr_y)
    let tl = @exwin.pixel_rgb(px, VERIFY_WIDTH, tl_x, tl_y)
    let br = @exwin.pixel_rgb(px, VERIFY_WIDTH, br_x, br_y)

    if opts.window {
      let sc = @exwin_rhi.open(dev, opts, clear_color=clear)
      let swap_pipe = sc.create_pipeline_desc(
        @rhi.PipelineDesc::graphics(
          vert,
          frag,
          vert_entry=vs_entry,
          frag_entry=fs_entry,
          vertex_layouts=layouts,
          push_constant_size=16,
          color_targets=[
            @rhi.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      let _ = @exwin_rhi.run_window(sc, opts, (_f) => {
        let frame_cmd = sc.begin_frame()
        frame_cmd.bind_pipeline(swap_pipe)
        frame_cmd.bind_vertex(0, vbuf, 0)
        frame_cmd.push_constants_floats(swap_pipe, push_bl, 0)
        frame_cmd.draw(6, 1)
        frame_cmd.push_constants_floats(swap_pipe, push_tr, 0)
        frame_cmd.draw(6, 1)
        sc.end_frame(frame_cmd)
      })
      swap_pipe.destroy()
      sc.destroy()
    }

    let errs = dev.validation_errors()
    pipe.destroy()
    rt.destroy()
    vbuf.destroy()
    dev.destroy()
    let bg = (CLEAR_R, CLEAR_G, CLEAR_B)
    let ok = errs == 0 &&
      !@exwin.close_to(bl, bg, 8) &&
      !@exwin.close_to(tr, bg, 8) &&
      @exwin.close_to(tl, bg, 4) &&
      @exwin.close_to(br, bg, 4)
    if ok {
      println(
        "[rhi/push-constant] OK — two quads placed via push constants (bl=\{@exwin.rgb_text(bl)} tr=\{@exwin.rgb_text(tr)} tl=\{@exwin.rgb_text(tl)} br=\{@exwin.rgb_text(br)}, 0 validation errors)",
      )
    } else {
      println(
        "[rhi/push-constant] FAIL — bl=\{@exwin.rgb_text(bl)} tr=\{@exwin.rgb_text(tr)} tl=\{@exwin.rgb_text(tl)} br=\{@exwin.rgb_text(br)} validation_errors=\{errs}",
      )
    }
  } catch {
    err => println("[rhi/push-constant] FAIL — \{err}")
  }
}
