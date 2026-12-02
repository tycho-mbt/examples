// rhi/msaa-offscreen — Cross-backend offscreen 4x MSAA render pass + resolve
// (Vulkan / DX12 / WebGPU-native / WebGPU-JS).
//
// Absorbs the former `webgpu/rhi-msaa`: renders a diagonal white triangle into
// a 4x MSAA attachment, resolves to 1x RGBA8, and verifies anti-aliased edge pixels.

///|
const VERIFY_WIDTH : Int = 800

///|
const VERIFY_HEIGHT : Int = 600

///|
pub async fn run() -> Unit {
  let opts = @exwin.Options::parse("rhi/msaa-offscreen")
  try {
    let dev = @exwin_rhi.open_device(opts)
    let (vert, frag, vs_entry, fs_entry) = @exwin_rhi.select_shaders(
      dev, spv_vert, spv_frag, wgsl_source, dxil_vert~, dxil_frag~, msl_vert~, msl_frag~,
    )
    let msaa_tex = dev.create_render_target(
      VERIFY_WIDTH,
      VERIFY_HEIGHT,
      @rhi.TextureFormat::RGBA8,
      @rhi.SampleCount::X4,
    )
    let resolve_tex = dev.create_render_target(
      VERIFY_WIDTH,
      VERIFY_HEIGHT,
      @rhi.TextureFormat::RGBA8,
      @rhi.SampleCount::X1,
    )
    let off_pipe = dev.create_graphics_pipeline(
      @rhi.PipelineDesc::graphics(
        vert,
        frag,
        vert_entry=vs_entry,
        frag_entry=fs_entry,
        raster=@rhi.RasterState::new(samples=@rhi.SampleCount::X4),
        color_targets=[
          @rhi.ColorTargetState::new(format=@rhi.TextureFormat::RGBA8),
        ],
      ),
    )

    let off_cmd = dev.begin_commands()
    off_cmd.render_pass(
      [
        @rhi.RenderTargetDesc::new(
          msaa_tex.id(),
          load_op=@rhi.LoadOp::Clear,
          store_op=@rhi.StoreOp::DontCare,
          clear_color=@rhi.ClearColor::black(),
          resolve_texture=resolve_tex.id(),
        ),
      ],
      fn(pass) {
        pass.bind_pipeline(off_pipe)
        pass.draw(3, 1)
      },
    )
    dev.end_commands(off_cmd)

    let resolved = @exwin_rhi.read_texture(resolve_tex)
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, resolved)

    let mut white = 0
    let mut black = 0
    let mut partial = 0
    let n = VERIFY_WIDTH * VERIFY_HEIGHT
    for i = 0; i < n; i = i + 1 {
      let v = resolved[i * 4].to_int()
      if v > 240 {
        white = white + 1
      } else if v < 10 {
        black = black + 1
      } else if v >= 20 && v <= 235 {
        partial = partial + 1
      }
    }

    let mut frames = 0
    if opts.window {
      let sc = @exwin_rhi.open(dev, opts)
      frames = @exwin_rhi.run_window(sc, opts, (_f) => {
        sc.present_texture(resolve_tex)
      })
      sc.destroy()
    }

    let errs = dev.validation_errors()
    off_pipe.destroy()
    resolve_tex.destroy()
    msaa_tex.destroy()
    dev.destroy()
    println(
      "[rhi/msaa-offscreen] white=\{white} black=\{black} partial_aa=\{partial} frames=\{frames}",
    )
    if white > 100 && black > 100 && partial > 5 && errs == 0 {
      println(
        "[rhi/msaa-offscreen] OK — 4x MSAA offscreen resolve produced \{partial} anti-aliased edge pixels, 0 validation errors",
      )
    } else {
      println(
        "[rhi/msaa-offscreen] FAIL — white=\{white} black=\{black} partial=\{partial} errs=\{errs}",
      )
    }
  } catch {
    err => println("[rhi/msaa-offscreen] FAIL — \{err}")
  }
}
