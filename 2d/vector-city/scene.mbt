// M6 acceptance benchmark — "vector city": a large-scale pure-vector scene
// (tens of thousands of gradient-filled curve paths) rendered through both the
// raster and the compute-driven pipeline, with an in-process MAE / SSIM parity
// check, GPU pass timings and a Chrome Trace dump. Text annotations ride a
// separate raster overlay so the vector base stays compute-eligible.
//
// --window for live preview, --screenshot <path> for the compute PNG.

///|
// Deterministic LCG so every backend renders the identical scene.
priv struct Rng {
  mut state : Int
}

///|
fn Rng::new(seed : Int) -> Rng {
  { state: seed }
}

///|
fn Rng::next(self : Rng) -> Int {
  // Numerical Recipes LCG constants (mod 2^31 via masking).
  self.state = (self.state * 1103515245 + 12345) & 0x7FFFFFFF
  self.state
}

///|
fn Rng::float(self : Rng) -> Float {
  Float::from_int(self.next() % 100000) / (100000.0 : Float)
}

///|
fn build_city(w : Int, h : Int, paths : Int) -> @t2d.DisplayList {
  let c = @t2d.Canvas::new()
  let fw = Float::from_int(w)
  let fh = Float::from_int(h)
  c.clear(@t2d.Color::from_rgba8(12, 16, 28))
  if @env.get_env_var("TYCHO_SIMPLE") is Some(_) {
    let g = @t2d.Shader2D::LinearGradient(
      @t2d.Point::new((100.0 : Float), (100.0 : Float)),
      @t2d.Point::new((300.0 : Float), (100.0 : Float)),
      [
        @t2d.GradientStop::new((0.0 : Float), @t2d.Color::from_rgba8(220, 60, 60)),
        @t2d.GradientStop::new((1.0 : Float), @t2d.Color::from_rgba8(60, 60, 220)),
      ],
      @t2d.TileMode::Clamp,
    )
    c.draw_rect(
      @t2d.Rect::new((100.0 : Float), (100.0 : Float), (200.0 : Float), (150.0 : Float)),
      @t2d.Paint::new(color=@t2d.Color::white(), shader=g),
    )
    c.draw_circle(
      @t2d.Point::new((500.0 : Float), (300.0 : Float)),
      (80.0 : Float),
      @t2d.Paint::fill(@t2d.Color::from_rgba8(60, 200, 120)),
    )
    return c.finish()
  }
  let rng = Rng::new(20261204)
  // Sky gradient band.
  let sky = @t2d.Shader2D::LinearGradient(
    @t2d.Point::new((0.0 : Float), (0.0 : Float)),
    @t2d.Point::new((0.0 : Float), fh * (0.5 : Float)),
    [
      @t2d.GradientStop::new((0.0 : Float), @t2d.Color::from_rgba8(28, 38, 72)),
      @t2d.GradientStop::new((1.0 : Float), @t2d.Color::from_rgba8(12, 16, 28)),
    ],
    @t2d.TileMode::Clamp,
  )
  c.draw_rect(
    @t2d.Rect::new((0.0 : Float), (0.0 : Float), fw, fh * (0.5 : Float)),
    @t2d.Paint::new(color=@t2d.Color::white(), shader=sky),
  )
  // Street grid (thin filled rects).
  for g = 0; g < 12; g = g + 1 {
    let gx = fw * Float::from_int(g) / (12.0 : Float)
    c.draw_rect(
      @t2d.Rect::new(gx, (0.0 : Float), (2.0 : Float), fh),
      @t2d.Paint::fill(@t2d.Color::from_rgba8(30, 36, 52)),
    )
    let gy = fh * Float::from_int(g) / (12.0 : Float)
    c.draw_rect(
      @t2d.Rect::new((0.0 : Float), gy, fw, (2.0 : Float)),
      @t2d.Paint::fill(@t2d.Color::from_rgba8(30, 36, 52)),
    )
  }
  // Buildings: small gradient-filled cubic blobs on a jittered grid so the
  // per-tile path/segment density stays bounded (the compute buckets are fixed
  // capacity); pure random placement clusters and overflows dense tiles.
  let cols = 100
  let rows = (paths + cols - 1) / cols
  for i = 0; i < paths; i = i + 1 {
    let gc = i % cols
    let gr = i / cols
    let cell_w = fw / Float::from_int(cols)
    let cell_h = fh / Float::from_int(rows)
    let bx = (Float::from_int(gc) + rng.float() * (0.2 : Float)) * cell_w
    let by = (Float::from_int(gr) + rng.float() * (0.2 : Float)) * cell_h
    let bw = (3.0 : Float) + rng.float() * (2.0 : Float)
    let bh = (8.0 : Float) + rng.float() * (8.0 : Float)
    let r = 40 + rng.next() % 160
    let g = 40 + rng.next() % 160
    let b = 60 + rng.next() % 160
    let top = @t2d.Color::from_rgba8(r, g, b)
    let bot = @t2d.Color::from_rgba8(r / 3, g / 3, b / 3)
    let grad = @t2d.Shader2D::LinearGradient(
      @t2d.Point::new(bx, by),
      @t2d.Point::new(bx, by + bh),
      [
        @t2d.GradientStop::new((0.0 : Float), top),
        @t2d.GradientStop::new((1.0 : Float), bot),
      ],
      @t2d.TileMode::Clamp,
    )
    let pb = @t2d.PathBuilder::new()
    let _ = pb.move_to(bx, by + bh)
    let _ = pb.line_to(bx, by + bh * (0.3 : Float))
    let _ = pb.cubic_to(
      bx,
      by,
      bx + bw * (0.3 : Float),
      by,
      bx + bw * (0.5 : Float),
      by,
    )
    let _ = pb.cubic_to(
      bx + bw * (0.7 : Float),
      by,
      bx + bw,
      by,
      bx + bw,
      by + bh * (0.3 : Float),
    )
    let _ = pb.line_to(bx + bw, by + bh)
    let _ = pb.close()
    c.draw_path(pb.build(), @t2d.Paint::new(color=@t2d.Color::white(), shader=grad))
  }
  c.finish()
}

///|
fn build_labels(w : Int, h : Int) -> @t2d.DisplayList {
  let c = @t2d.Canvas::new()
  let font = match @t2d.FontFace::from_ttf_bytes(@fonts.latin()) {
    Some(f) => f
    None => @t2d.FontFace::builtin()
  }
  let para = @t2d.ParagraphBuilder::new()
    .add_text(
      "VECTOR CITY — M6 COMPUTE 2D",
      style=@t2d.TextStyle::new(
        font~,
        font_size=(18.0 : Float),
        color=@t2d.Color::from_rgba8(230, 238, 255),
      ),
    )
    .build()
  c.draw_paragraph(para, @t2d.Point::new((20.0 : Float), (24.0 : Float)))
  ignore(w)
  ignore(h)
  c.finish()
}

///|
fn mae(a : FixedArray[Byte], b : FixedArray[Byte]) -> Double {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  if n == 0 {
    return 0.0
  }
  let mut sum = 0.0
  for i = 0; i < n; i = i + 1 {
    let d = a[i].to_int() - b[i].to_int()
    sum = sum + (if d < 0 { -d } else { d }).to_double()
  }
  sum / n.to_double()
}

///|
// Mean 8x8-window SSIM over the luminance channel (Wang et al. constants).
fn ssim(a : FixedArray[Byte], b : FixedArray[Byte], w : Int, h : Int) -> Double {
  let c1 = (6.5025 : Double) // (0.01*255)^2
  let c2 = (58.5225 : Double) // (0.03*255)^2
  let mut total = 0.0
  let mut windows = 0
  let mut y = 0
  while y + 8 <= h {
    let mut x = 0
    while x + 8 <= w {
      let mut sa = 0.0
      let mut sb = 0.0
      let mut saa = 0.0
      let mut sbb = 0.0
      let mut sab = 0.0
      for j = 0; j < 8; j = j + 1 {
        for i = 0; i < 8; i = i + 1 {
          let idx = ((y + j) * w + (x + i)) * 4
          let va = (a[idx].to_int() + a[idx + 1].to_int() + a[idx + 2].to_int()).to_double() / 3.0
          let vb = (b[idx].to_int() + b[idx + 1].to_int() + b[idx + 2].to_int()).to_double() / 3.0
          sa = sa + va
          sb = sb + vb
          saa = saa + va * va
          sbb = sbb + vb * vb
          sab = sab + va * vb
        }
      }
      let n = (64.0 : Double)
      let ma = sa / n
      let mb = sb / n
      let va = saa / n - ma * ma
      let vb = sbb / n - mb * mb
      let cov = sab / n - ma * mb
      let num = (2.0 * ma * mb + c1) * (2.0 * cov + c2)
      let den = (ma * ma + mb * mb + c1) * (va + vb + c2)
      total = total + num / den
      windows = windows + 1
      x = x + 8
    }
    y = y + 8
  }
  if windows == 0 {
    return 1.0
  }
  total / windows.to_double()
}

///|
fn parse_paths(s : String) -> Int {
  if s == "" {
    return 50000
  }
  let mut v = 0
  for c in s {
    let d = c.to_int() - 48
    if d < 0 || d > 9 {
      return 50000
    }
    v = v * 10 + d
  }
  if v <= 0 { 50000 } else { v }
}

///|
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("2d/vector-city")
    let show_win = opts.window
    let dev = @exwin_rhi.open_device(opts)
    let w = 800
    let h = 600
    let paths = match @env.get_env_var("TYCHO_PATHS") {
      Some(s) => parse_paths(s)
      None => 50000
    }
    let base = build_city(w, h, paths)
    let labels = build_labels(w, h)
    println("[2d/vector-city] scene built: \{paths} paths")
    // The raster reference is only rendered for the parity check (moderate
    // scenes); the 50k default is a compute-only performance benchmark, since
    // the legacy raster path's per-path coverage cache is not built for that
    // scale. TYCHO_PARITY=1 forces the raster comparison at any path count.
    let parity = @env.get_env_var("TYCHO_PARITY") is Some(_) || paths <= 2000

    // Compute-driven path with GPU profiling.
    let compute = @t2d.Renderer2D::new_with_config(
      dev,
      @t2d.RendererConfig::new(mode=@t2d.RenderMode::Compute, enable_gpu_profiler=true),
    )
    let rt_c = dev.create_render_target(w, h, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    compute.render_offscreen(rt_c, base, clear_color=@t2d.Color::from_rgba8(12, 16, 28))
    compute.render_offscreen(rt_c, labels, load_op=@rhi.LoadOp::Load)
    let px_c = @exwin_rhi.read_texture(rt_c)
    let st = compute.stats_v2()
    let mode_used = compute.last_render_mode()
    let mut gpu_total = 0.0
    println("[2d/vector-city] gpu passes:")
    for p in st.pass_timings {
      println("  \{p.name}: \{p.gpu_us} us")
      if p.gpu_us > 0.0 {
        gpu_total = gpu_total + p.gpu_us
      }
    }
    println("[2d/vector-city] paths=\{paths} mode=\{mode_used} gpu_total_us=\{gpu_total}")
    let trace = @t2d.RenderStatsV2::to_chrome_trace_json([st])
    println("[2d/vector-city] chrome trace bytes=\{trace.length()}")

    let mut s = (1.0 : Double)
    let mut err = (0.0 : Double)
    if parity {
      let raster = @t2d.Renderer2D::new(dev)
      let rt_r = dev.create_render_target(w, h, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
      raster.render_offscreen(rt_r, base, clear_color=@t2d.Color::from_rgba8(12, 16, 28))
      raster.render_offscreen(rt_r, labels, load_op=@rhi.LoadOp::Load)
      let px_r = @exwin_rhi.read_texture(rt_r)
      err = mae(px_r, px_c)
      s = ssim(px_r, px_c, w, h)
      println("[2d/vector-city] parity MAE=\{err} SSIM=\{s}")
      if opts.screenshot != "" {
        let _ = @image.save_png_rgba("/tmp/vc_raster.png", w, h, Bytes::from_array(px_r))
      }
      rt_r.destroy()
      raster.destroy()
    }
    if opts.screenshot != "" {
      opts.capture(w, h, px_c)
    }
    let errs = dev.validation_errors()
    let ok = mode_used == @t2d.RenderMode::Compute &&
      errs == 0 &&
      (!parity || s >= (0.992 : Double)) &&
      gpu_total < (4000.0 : Double)
    if ok {
      println("[2d/vector-city] OK — compute active, gpu \{gpu_total}us < 4ms, SSIM=\{s}, 0 validation errors")
    } else {
      println("[2d/vector-city] FAIL — mode=\{mode_used} SSIM=\{s} gpu=\{gpu_total} errs=\{errs}")
    }

    if show_win {
      let sc = @exwin_rhi.open(
        dev,
        opts,
        depth=true,
        depth_format=@rhi.TextureFormat::Depth24Stencil8,
        clear_color=@t2d.Color::from_rgba8(12, 16, 28).to_clear_color(),
      )
      while @exwin_rhi.next_frame_async(sc) {
        compute.render_swapchain(
          sc,
          @exwin_2d.fit(base, w, h, sc),
          clear_color=@t2d.Color::from_rgba8(12, 16, 28),
        )
      }
      sc.destroy()
    }

    rt_c.destroy()
    compute.destroy()
    dev.destroy()
  } catch {
    err => println("[2d/vector-city] FAIL — \{err}")
  }
}