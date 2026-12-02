// rhi/window — Cross-backend RHI presentation swapchain example
// (Vulkan / DX12 / WebGPU-native / WebGPU-JS canvas).
//
// Absorbs the former `webgpu/window`: presents 3 verified frames to a live
// swapchain (OS window on native, HTMLCanvasElement on browser) AND verifies
// an identical 800x600 offscreen frame for consistent `--screenshot` export.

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
pub async fn run() -> Unit {
  let opts = @exwin.Options::parse("rhi/window")
  try {
    let dev = @exwin_rhi.open_device(opts, headless=Some(false))
    let (vert, frag, vs_entry, fs_entry) = @exwin_rhi.select_shaders(
      dev, spv_vert, spv_frag, wgsl_source, dxil_vert~, dxil_frag~, msl_vert~, msl_frag~,
    )
    let clear = @rhi.ClearColor::rgba(0.1, 0.2, 0.4, 1.0)

    // Render canonical 800x600 verification frame so native and JS export the exact same PNG.
    let rt = dev.create_render_target(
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
        color_targets=[
          @rhi.ColorTargetState::new(format=@rhi.TextureFormat::RGBA8),
        ],
      ),
    )
    let off_cmd = dev.begin_commands()
    off_cmd.render_pass(
      [@rhi.RenderTargetDesc::new(rt.id(), clear_color=clear)],
      fn(pass) {
        pass.bind_pipeline(off_pipe)
        pass.draw(3, 1)
      },
    )
    dev.end_commands(off_cmd)
    let px = @exwin_rhi.read_texture(rt)
    opts.capture(VERIFY_WIDTH, VERIFY_HEIGHT, px)

    // Also verify real presentation swapchain when the host provides a display/canvas.
    let mut frames = 0
    let sc_res : @rhi.Swapchain? = try {
      Some(@exwin_rhi.open(dev, opts, clear_color=clear))
    } catch {
      _ => None
    }
    match sc_res {
      Some(sc) => {
        let swap_pipe = sc.create_pipeline_desc(
          @rhi.PipelineDesc::graphics(
            vert,
            frag,
            vert_entry=vs_entry,
            frag_entry=fs_entry,
            color_targets=[
              @rhi.ColorTargetState::new(format=sc.color_format()),
            ],
          ),
        )
        let verified_frames = 3
        while frames < verified_frames && @exwin_rhi.next_frame_async(sc) {
          let cmd = sc.begin_frame()
          cmd.bind_pipeline(swap_pipe)
          cmd.draw(3, 1)
          sc.end_frame(cmd)
          frames = frames + 1
        }
        if opts.window {
          let _ = @exwin_rhi.run_window(sc, opts, (_f) => {
            let cmd = sc.begin_frame()
            cmd.bind_pipeline(swap_pipe)
            cmd.draw(3, 1)
            sc.end_frame(cmd)
          })
        }
        swap_pipe.destroy()
        sc.destroy()
      }
      None => ()
    }

    let bg = @exwin.pixel_rgb(px, VERIFY_WIDTH, 2, 2)
    let center = @exwin.pixel_rgb(px, VERIFY_WIDTH, VERIFY_WIDTH / 2, VERIFY_HEIGHT / 2)
    let errs = dev.validation_errors()
    off_pipe.destroy()
    rt.destroy()
    dev.destroy()
    let ok = errs == 0 &&
      @exwin.close_to(bg, (CLEAR_R, CLEAR_G, CLEAR_B), 3) &&
      !@exwin.close_to(center, (CLEAR_R, CLEAR_G, CLEAR_B), 6)
    if ok {
      println(
        "[rhi/window] OK — presented \{frames} swapchain frames + verified \{VERIFY_WIDTH}x\{VERIFY_HEIGHT} frame (bg=\{@exwin.rgb_text(bg)}, center=\{@exwin.rgb_text(center)}, 0 validation errors)",
      )
    } else {
      println(
        "[rhi/window] FAIL — frames=\{frames} bg=\{@exwin.rgb_text(bg)} center=\{@exwin.rgb_text(center)} validation_errors=\{errs}",
      )
    }
  } catch {
    err => println("[rhi/window] FAIL — \{err}")
  }
}
