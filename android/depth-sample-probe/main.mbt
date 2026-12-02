// android/depth-sample-probe — isolates sampling a JUST-WRITTEN depth buffer.
//
// Mirrors the 3D renderer's SSAO path: render a fullscreen triangle that writes
// a known depth (NDC z = 0 -> window depth 0.5) into a Depth32F attachment,
// transition it for sampling, then sample it in a second pass of the SAME
// command buffer and output the depth as grayscale. Read back the centre texel:
// it must be ~128 (0.5). If it is 0, depth-as-sample-texture reads are broken on
// this driver — the root cause of `3d/ssao` reporting delta=0 on Adreno.

fn centre(px : FixedArray[Byte]) -> (Int, Int, Int) {
  let i = ((32 * 64) + 32) * 4
  (px[i].to_int(), px[i + 1].to_int(), px[i + 2].to_int())
}

fn main {
  try {
    let dev = @tycho.Device::new_desc(@tycho.DeviceDesc::new("depth-sample-probe", headless=true))
    let scene = dev.create_render_target(64, 64, @tycho.TextureFormat::RGBA8, @tycho.SampleCount::X1)
    let out = dev.create_render_target(64, 64, @tycho.TextureFormat::RGBA8, @tycho.SampleCount::X1)
    let depth = dev.create_depth_texture_format(64, 64, @tycho.TextureFormat::Depth32F, @tycho.SampleCount::X1)
    let ds = @tycho.DepthStencilState::new(
      depth_test=true,
      write=true,
      compare=@tycho.CompareOp::Less,
      format=@tycho.TextureFormat::Depth32F,
    )
    let depth_pipe = dev.create_graphics_pipeline(
      @tycho.PipelineDesc::graphics(
        spv_vert,
        spv_color,
        depth_stencil=ds,
        color_targets=[@tycho.ColorTargetState::new(format=@tycho.TextureFormat::RGBA8)],
      ),
    )
    let sample_pipe = dev.create_graphics_pipeline(
      @tycho.PipelineDesc::graphics(
        spv_vert,
        spv_sample,
        color_targets=[@tycho.ColorTargetState::new(format=@tycho.TextureFormat::RGBA8)],
        texture_slots=1,
      ),
    )
    let samp = dev.create_sampler_desc(
      @tycho.SamplerDesc::new(
        mag=@tycho.Filter::Nearest,
        min=@tycho.Filter::Nearest,
        mipmap=@tycho.Filter::Nearest,
        address=@tycho.AddressMode::ClampToEdge,
      ),
    )

    let cmd = dev.begin_commands()
    cmd.render_pass(
      [@tycho.RenderTargetDesc::new(scene.id(), clear_color=@tycho.ClearColor::rgba(0.0, 0.0, 0.0, 1.0))],
      depth=@tycho.DepthTargetDesc::new(depth.id(), store_op=@tycho.StoreOp::Store, clear_depth=(1.0 : Float)),
      fn(pass) {
        pass.bind_pipeline(depth_pipe)
        pass.draw(3, 1)
      },
    )
    cmd.transition_for_sampling(depth)
    cmd.render_pass(
      [@tycho.RenderTargetDesc::new(out.id(), clear_color=@tycho.ClearColor::rgba(0.0, 0.0, 0.0, 1.0))],
      fn(pass) {
        pass.bind_pipeline(sample_pipe)
        pass.bind_texture(sample_pipe, 0, depth, samp)
        pass.draw(3, 1)
      },
    )
    dev.end_commands(cmd)

    let px = out.readback()
    let (cr, cg, cb) = centre(px)
    match @env.get_env_var("TYCHO_SCREENSHOT") {
      Some(path) =>
        if path != "" {
          let status = try {
            @image.save_png_rgba(path, 64, 64, Bytes::from_array(px))
            "ok"
          } catch {
            _ => "failed"
          }
          println("[android/depth-sample-probe] screenshot=" + path + " " + status)
        }
      None => ()
    }
    let errs = dev.validation_errors()
    depth_pipe.destroy()
    sample_pipe.destroy()
    samp.destroy()
    scene.destroy()
    out.destroy()
    depth.destroy()
    dev.destroy()
    // NDC z=0 maps to window depth 0.5 -> ~128 in an 8-bit grayscale readback.
    let ok = cr >= 100 && cr <= 156 && errs == 0
    if ok {
      println("[android/depth-sample-probe] OK — depth sample reads back: centre=(\{cr},\{cg},\{cb})")
    } else {
      println("[android/depth-sample-probe] FAIL — centre=(\{cr},\{cg},\{cb}) errs=\{errs} (expected ~128)")
    }
  } catch {
    err => println("[android/depth-sample-probe] FAIL — \{err}")
  }
}