// rhi/texture — Cross-backend RHI sampled 2x2 RGBA texture (Vulkan / DX12 / WebGPU-native / WebGPU-JS).
//
// Absorbs the former `webgpu/rhi-texture`: uploads a 2x2 RGBA8 texture
// (red, green / blue, white), samples it with a nearest/clamp sampler, and
// checks all four quadrants match their uploaded texels.

///|
const VERIFY_WIDTH : Int = 800

///|
const VERIFY_HEIGHT : Int = 600

///|
/// 2x2 RGBA8 texels: top-left red, top-right green, bottom-left blue, bottom-right white.
let texels : Bytes = b"\xFF\x00\x00\xFF\x00\xFF\x00\xFF\x00\x00\xFF\xFF\xFF\xFF\xFF\xFF"

///|
pub async fn run() -> Unit {
  let opts = @exwin.Options::parse("rhi/texture")
  try {
    let dev = @exwin_rhi.open_device(opts)
    let (vert, frag, vs_entry, fs_entry) = @exwin_rhi.select_shaders(
      dev, spv_vert, spv_frag, wgsl_source, dxil_vert~, dxil_frag~, msl_vert~, msl_frag~,
    )
    let tex = dev.create_texture_desc(
      @rhi.TextureDesc::new(
        2,
        2,
        @rhi.TextureFormat::RGBA8,
        usage=@rhi.TextureUsage::sampled().combine(@rhi.TextureUsage::copy_dst()),
      ),
      texels,
    )
    let samp = dev.create_sampler_desc(
      @rhi.SamplerDesc::new(
        mag=@rhi.Filter::Nearest,
        min=@rhi.Filter::Nearest,
        mipmap=@rhi.Filter::Nearest,
        address=@rhi.AddressMode::ClampToEdge,
      ),
    )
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
        texture_slots=1,
        color_targets=[
          @rhi.ColorTargetState::new(format=@rhi.TextureFormat::RGBA8),
        ],
      ),
    )
    let cmd = dev.begin_commands()
    cmd.render_pass(
      [@rhi.RenderTargetDesc::new(rt.id())],
      fn(pass) {
        pass.bind_pipeline(pipe)
        pass.bind_texture(pipe, 0, tex, samp)
        pass.draw(6, 1)
      },
    )
    dev.end_commands(cmd)
    let px = @exwin_rhi.read_texture(rt)
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)

    let tl = @exwin.pixel_rgb(px, VERIFY_WIDTH, VERIFY_WIDTH / 4, VERIFY_HEIGHT / 4)
    let tr = @exwin.pixel_rgb(px, VERIFY_WIDTH, VERIFY_WIDTH * 3 / 4, VERIFY_HEIGHT / 4)
    let bl = @exwin.pixel_rgb(px, VERIFY_WIDTH, VERIFY_WIDTH / 4, VERIFY_HEIGHT * 3 / 4)
    let br = @exwin.pixel_rgb(px, VERIFY_WIDTH, VERIFY_WIDTH * 3 / 4, VERIFY_HEIGHT * 3 / 4)
    let mut frames = 1

    if opts.window {
      let sc = @exwin_rhi.open(dev, opts)
      let swap_pipe = sc.create_pipeline_desc(
        @rhi.PipelineDesc::graphics(
          vert,
          frag,
          vert_entry=vs_entry,
          frag_entry=fs_entry,
          texture_slots=1,
          color_targets=[
            @rhi.ColorTargetState::new(format=sc.color_format()),
          ],
        ),
      )
      frames = @exwin_rhi.run_window(sc, opts, (_f) => {
        let frame_cmd = sc.begin_frame()
        frame_cmd.bind_pipeline(swap_pipe)
        frame_cmd.bind_texture(swap_pipe, 0, tex, samp)
        frame_cmd.draw(6, 1)
        sc.end_frame(frame_cmd)
      })
      swap_pipe.destroy()
      sc.destroy()
    }

    let errs = dev.validation_errors()
    pipe.destroy()
    rt.destroy()
    samp.destroy()
    tex.destroy()
    dev.destroy()
    let ok = @exwin.close_to(tl, (255, 0, 0), 4) &&
      @exwin.close_to(tr, (0, 255, 0), 4) &&
      @exwin.close_to(bl, (0, 0, 255), 4) &&
      @exwin.close_to(br, (255, 255, 255), 4) &&
      errs == 0
    if ok {
      println(
        "[rhi/texture] OK — 2x2 texture quadrants matched (tl=\{@exwin.rgb_text(tl)} tr=\{@exwin.rgb_text(tr)} bl=\{@exwin.rgb_text(bl)} br=\{@exwin.rgb_text(br)}, frames=\{frames}, 0 validation errors)",
      )
    } else {
      println(
        "[rhi/texture] FAIL — tl=\{@exwin.rgb_text(tl)} tr=\{@exwin.rgb_text(tr)} bl=\{@exwin.rgb_text(bl)} br=\{@exwin.rgb_text(br)} validation_errors=\{errs}",
      )
    }
  } catch {
    err => println("[rhi/texture] FAIL — \{err}")
  }
}
