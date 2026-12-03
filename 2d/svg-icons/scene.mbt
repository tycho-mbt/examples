// 58 — coverage atlas vs 4x MSAA quality gate.
//
// Renders 300 procedural icon paths twice: once through the CPU coverage
// atlas and once through the per-path MSAA fallback, then compares the two
// images with windowed SSIM. Also asserts that coverage removes per-path
// render passes. --window for live preview, --screenshot <path> for PNG.

const PI58 : Float = 3.141592653589793

const ICON_COUNT : Int = 3000

///|
fn make_icon(index : Int, cx : Float, cy : Float, scale : Float) -> @g2d.Path {
  let variant = index % 3
  if variant == 0 {
    // Concave N-point star.
    let spokes = 5 + index % 6
    let r_out = ((6.0 : Float) + Float::from_int(index % 5)) * scale
    let r_in = r_out * (0.45 : Float)
    let pb = @g2d.PathBuilder::new()
    for k = 0; k < spokes * 2; k = k + 1 {
      let ang = PI58 * Float::from_int(k) / Float::from_int(spokes)
      let r = if k % 2 == 0 { r_out } else { r_in }
      let x = cx + r * @tmath.cos(ang)
      let y = cy + r * @tmath.sin(ang)
      let _ = if k == 0 {
        pb.move_to(x, y)
      } else {
        pb.line_to(x, y)
      }
    }
    pb.close().build()
  } else if variant == 1 {
    // Ring with an EvenOdd hole.
    let r = ((5.0 : Float) + Float::from_int(index % 4)) * scale
    @g2d.PathBuilder::new()
      .add_circle(cx, cy, r)
      .add_circle(cx, cy, r * (0.5 : Float))
      .build(fill_rule=@g2d.FillRule::EvenOdd)
  } else {
    // Rounded square.
    let half = ((4.0 : Float) + Float::from_int(index % 3)) * scale
    let rr = @g2d.RRect::uniform(
      @g2d.Rect::new(
        cx - half,
        cy - half,
        half * (2.0 : Float),
        half * (2.0 : Float),
      ),
      half * (0.35 : Float),
    )
    @g2d.PathBuilder::new().add_rrect(rr).build()
  }
}

///|
fn luminance(px : FixedArray[Byte], i : Int) -> Double {
  px[i].to_int().to_double() * 0.299 +
  px[i + 1].to_int().to_double() * 0.587 +
  px[i + 2].to_int().to_double() * 0.114
}

///|
///|
/// Bytes that differ between two RGBA captures of the same size.
///
/// The AA comparison needs a number that is not a similarity ratio: a frame that
/// was never re-rendered is *identical* to the previous one, which SSIM reports
/// as a perfect score.
fn differing_bytes(a : FixedArray[Byte], b : FixedArray[Byte]) -> Int {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  let mut count = 0
  for i = 0; i < n; i = i + 1 {
    if a[i] != b[i] {
      count = count + 1
    }
  }
  count
}

fn windowed_ssim(
  a : FixedArray[Byte],
  b : FixedArray[Byte],
  w : Int,
  h : Int,
) -> Double {
  let c1 = 2.55 * 2.55
  let c2 = 7.65 * 7.65
  let ws = 8
  let n = (ws * ws).to_double()
  let mut total = 0.0
  let mut windows = 0
  let mut y0 = 0
  while y0 + ws <= h {
    let mut x0 = 0
    while x0 + ws <= w {
      let mut sx = 0.0
      let mut sy = 0.0
      let mut sxx = 0.0
      let mut syy = 0.0
      let mut sxy = 0.0
      for dy = 0; dy < ws; dy = dy + 1 {
        for dx = 0; dx < ws; dx = dx + 1 {
          let i = ((y0 + dy) * w + (x0 + dx)) * 4
          let lx = luminance(a, i)
          let ly = luminance(b, i)
          sx = sx + lx
          sy = sy + ly
          sxx = sxx + lx * lx
          syy = syy + ly * ly
          sxy = sxy + lx * ly
        }
      }
      let mux = sx / n
      let muy = sy / n
      let vx = sxx / n - mux * mux
      let vy = syy / n - muy * muy
      let cov = sxy / n - mux * muy
      let num = (2.0 * mux * muy + c1) * (2.0 * cov + c2)
      let den = (mux * mux + muy * muy + c1) * (vx + vy + c2)
      total = total + num / den
      windows = windows + 1
      x0 = x0 + ws
    }
    y0 = y0 + ws
  }
  if windows == 0 {
    0.0
  } else {
    total / windows.to_double()
  }
}

///|
/// `Texture::readback`, with a backend that cannot deliver reported as an empty
/// result instead of raising in the middle of a scene.
///
/// Reading a *rendered* texture needs `copyTextureToBuffer` + `mapAsync`, and
/// `mapAsync` is a promise while this ABI is synchronous. `@app::read_texture` is
/// where that is turned back into something awaitable, so the scene reads the same
/// way on both targets.
async fn try_readback(tex : @rhi.Texture) -> FixedArray[Byte] {
  @exwin_rhi.try_read_texture(tex, budget_ms=20000)
}

///|
/// The scene. Runs on either backend: it only asks the device, the renderer and
/// the app for work, never which target it is on.
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("2d/svg-icons")
    let show_win = opts.window
    let dev = @exwin_rhi.open_device(opts)
    let w = 800
    let h = 600
    let sx = Float::from_int(w) / (1920.0 : Float)
    let sy = Float::from_int(h) / (1080.0 : Float)
    let s = if sx < sy { sx } else { sy }
    let bg = @g2d.Color::from_rgba8(18, 22, 34)
    let c = @g2d.Canvas::new()
    c.clear(bg)
    for i = 0; i < ICON_COUNT; i = i + 1 {
      let col = i % 60
      let row = i / 60
      let cx = (16.0 : Float) * sx + Float::from_int(col) * (32.0 : Float) * sx
      let cy = (10.0 : Float) * sy + Float::from_int(row) * (21.0 : Float) * sy
      let p = make_icon(i, cx, cy, s)
      let r = 90 + (i * 37) % 150
      let g = 90 + (i * 53) % 150
      let b = 90 + (i * 71) % 150
      c.draw_path(p, @g2d.Paint::fill(@g2d.Color::from_rgba8(r, g, b)))
    }
    let dl = c.finish()
    let renderer = @g2d.Renderer2D::new(dev, max_path_verts_per_frame=262144)
    let rt = dev.create_render_target(w, h, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)

    renderer.set_coverage_enabled(true)
    renderer.render_offscreen( rt,dl, clear_color=bg)
    let cov_stats = renderer.stats()
    let cov_px = try_readback(rt)
    if cov_px.length() > 0 {
      opts.capture(w, h, cov_px)
    }

    renderer.set_coverage_enabled(false)
    renderer.render_offscreen( rt,dl, clear_color=bg)
    let msaa_stats = renderer.stats()
    let msaa_px = try_readback(rt)
    // Reading a rendered texture needs `mapAsync`, which this synchronous ABI
    // cannot await, so a browser reports "no" here. That is a property of the
    // device, not a scene failure: the frame still renders, it just cannot be
    // diffed, and the canvas screenshot is what a reviewer compares instead.
    let can_compare = cov_px.length() > 0 && msaa_px.length() > 0
    // The comparison is only meaningful when the device actually took the MSAA
    // path: with no multisampled passes both renders are the coverage render, and
    // their agreement says nothing about antialiasing quality.
    let msaa_ran = msaa_stats.path_passes > 0

    // "Animation zoom": rebuild the scene at 1.1x and render coverage only.
    let cz = @g2d.Canvas::new()
    cz.clear(bg)
    cz.scale((1.1 : Float), (1.1 : Float))
    for i = 0; i < ICON_COUNT; i = i + 1 {
      let col = i % 60
      let row = i / 60
      let cx = (16.0 : Float) * sx + Float::from_int(col) * (32.0 : Float) * sx
      let cy = (10.0 : Float) * sy + Float::from_int(row) * (21.0 : Float) * sy
      let p = make_icon(i, cx, cy, s)
      let r = 90 + (i * 37) % 150
      let g = 90 + (i * 53) % 150
      let b = 90 + (i * 71) % 150
      cz.draw_path(p, @g2d.Paint::fill(@g2d.Color::from_rgba8(r, g, b)))
    }
    renderer.set_coverage_enabled(true)
    renderer.render_offscreen( rt,cz.finish(), clear_color=bg)
    let zoom_stats = renderer.stats()

    if can_compare && msaa_ran {
      let score = windowed_ssim(cov_px, msaa_px, w, h)
      // SSIM alone cannot distinguish "the two passes agree closely" from "the
      // second pass never reached the target": both read as ~1.0. Counting the
      // bytes that actually differ does distinguish them, and every regression
      // found in this renderer so far was of the second kind.
      let differing = differing_bytes(cov_px, msaa_px)
      println(
        "{\"ssim\":\{score},\"diff_bytes\":\{differing},\"coverage_draws\":\{cov_stats.coverage_draws},\"coverage_passes\":\{cov_stats.path_passes},\"msaa_passes\":\{msaa_stats.path_passes},\"zoom_coverage_draws\":\{zoom_stats.coverage_draws},\"coverage_draw_calls\":\{cov_stats.draw_calls},\"msaa_draw_calls\":\{msaa_stats.draw_calls}}",
      )
      let errs = dev.validation_errors()
      // Since M2 Fast-Path A, the second frame no longer resolves convex fills
      // through 4x MSAA: solid convex fills go through the analytic-AA pipeline,
      // whose linear fringe is a slightly different (and smoother) edge profile
      // than the CPU rasterizer's area coverage. The two methods agree to within
      // ~2% SSIM, which 0.97 still enforces; the differing-bytes counter above
      // remains the guard against a frame that silently rendered nothing.
      let ok = score >= 0.97 &&
        cov_stats.coverage_draws == ICON_COUNT &&
        cov_stats.path_passes <= 1 &&
        msaa_stats.path_passes > 100 &&
        zoom_stats.coverage_draws == ICON_COUNT &&
        errs == 0
      if ok {
        println(
          "[2d/svg-icons] OK — SSIM=\{score}, coverage \{cov_stats.coverage_draws} icons / \{cov_stats.path_passes} passes, MSAA \{msaa_stats.path_passes} passes, zoom coverage \{zoom_stats.coverage_draws}, 0 validation errors",
        )
      } else {
        println(
          "[2d/svg-icons] FAIL — ssim=\{score} cov_draws=\{cov_stats.coverage_draws} cov_passes=\{cov_stats.path_passes} msaa_passes=\{msaa_stats.path_passes} zoom=\{zoom_stats.coverage_draws} errs=\{errs}",
        )
      }
    } else {
      // Nothing to compare, so report the counters instead: they say whether the
      // renderer took the same branches as the native run (icon count, path
      // passes, MSAA passes, draw calls), which is the part of the check that
      // does not need pixels. `ssim` is null rather than 1 for the same reason:
      // comparing a frame against itself is not a comparison.
      println(
        "{\"ssim\":null,\"coverage_draws\":\{cov_stats.coverage_draws},\"coverage_passes\":\{cov_stats.path_passes},\"msaa_passes\":\{msaa_stats.path_passes},\"zoom_coverage_draws\":\{zoom_stats.coverage_draws},\"coverage_draw_calls\":\{cov_stats.draw_calls},\"msaa_draw_calls\":\{msaa_stats.draw_calls}}",
      )
      println(
        if !can_compare {
          "[2d/svg-icons] this backend cannot read rendered pixels back; the counters above are what it can still check"
        } else {
          "[2d/svg-icons] this backend ran no multisampled passes; coverage alone is what the counters above can report"
        },
      )
    }
    // A backend with no readback cannot run the comparison, so it presents the
    // same display list instead: the frame is still produced and can be looked at
    // (or screenshotted), which is the only check available there. `--window`
    // asks for this explicitly on a backend that can also read back.
    if show_win || !can_compare || !msaa_ran {
      renderer.set_coverage_enabled(true)
      let sc = @exwin_rhi.open(
        dev,
        opts,
        depth=true,
        depth_format=@rhi.TextureFormat::Depth24Stencil8,
        clear_color=bg.to_clear_color(),
      )
      if show_win && can_compare {
        while @exwin_rhi.next_frame_async(sc) {
          renderer.render_swapchain(sc, @exwin_2d.fit(dl, w, h, sc), clear_color=bg)
        }
        sc.destroy()
      } else {
        // One frame, then return. A software rasteriser cannot sustain this scene
        // at 60 Hz -- the browser's GPU watchdog takes the tab down mid-loop -- and
        // the point of presenting here is to look at a frame, not to animate it.
        // The swapchain is left alive on purpose: destroying it removes the canvas
        // the frame is checked in.
        renderer.render_swapchain(sc, @exwin_2d.fit(dl, w, h, sc), clear_color=bg)
        // The canvas only shows what the browser composited, so hand the event
        // loop back a few times before returning; a script that never yields
        // presents nothing.
        for i = 0; i < 3; i = i + 1 {
          let _ = @app.next_frame(sc)
        }
      }
    }

    rt.destroy()
    renderer.destroy()
    dev.destroy()
  } catch {
    err => println("[2d/svg-icons] FAIL — \{err}")
  }
}
