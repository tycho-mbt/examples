// M6 acceptance — "nurbs-2d-cad": a 2D engineering drawing whose geometry comes
// straight from `tycho_nurbs` (NurbsCurve2). Each NURBS profile is sampled with
// `point_at` into a closed fill path and rendered through the compute-driven
// pipeline, demonstrating CAD-grade 2D curve consumption with analytical AA.
// A raster/compute SSIM parity check guards visual fidelity.

///|
fn clamped_knots(degree : Int, nctrl : Int) -> @nurbs.KnotVector? {
  let n = nctrl + degree + 1
  let knots : Array[Double] = []
  for i = 0; i < n; i = i + 1 {
    let v = if i <= degree {
      (0.0 : Double)
    } else if i >= nctrl {
      (1.0 : Double)
    } else {
      Double::from_int(i - degree) / Double::from_int(nctrl - degree)
    }
    knots.push(v)
  }
  @nurbs.KnotVector::new(FixedArray::from_array(knots[:]))
}

///|
// Sample a NURBS curve into a closed fill path (device space).
fn nurbs_fill_path(
  ctrl : Array[(Double, Double)],
  samples : Int,
) -> @t2d.Path? {
  let degree = 3
  let pts : Array[@f64.DVec2] = []
  for p in ctrl {
    let (x, y) = p
    pts.push(@f64.DVec2::new(x, y))
  }
  let kv = match clamped_knots(degree, pts.length()) {
    Some(k) => k
    None => return None
  }
  let curve = match @nurbs.NurbsCurve2::from_points(
    degree,
    kv,
    FixedArray::from_array(pts[:]),
  ) {
    Some(cu) => cu
    None => return None
  }
  let pb = @t2d.PathBuilder::new()
  let mut first = true
  for i = 0; i <= samples; i = i + 1 {
    let u = Double::from_int(i) / Double::from_int(samples)
    match curve.point_at(u) {
      Some(p) => {
        let x = Float::from_double(p.x)
        let y = Float::from_double(p.y)
        if first {
          let _ = pb.move_to(x, y)
          first = false
        } else {
          let _ = pb.line_to(x, y)
        }
      }
      None => ()
    }
  }
  let _ = pb.close()
  Some(pb.build())
}

///|
// A smooth closed blob from radial NURBS control points (a CAD hole / boss).
fn blob_ctrl(cx : Double, cy : Double, r : Double, n : Int, wobble : Double, seed : Int) -> Array[(Double, Double)] {
  let pts : Array[(Double, Double)] = []
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = (s * 1103515245 + 12345) & 0x7FFFFFFF
    let jitter = 1.0 + (Double::from_int(s % 1000) / 1000.0 - 0.5) * wobble
    let ang = (6.283185307179586 : Float) * Float::from_int(i) / Float::from_int(n)
    let cv = @tmath.cos(ang).to_double()
    let sv = @tmath.sin(ang).to_double()
    pts.push((cx + cv * r * jitter, cy + sv * r * jitter))
  }
  // Wrap the first `degree` points so the clamped curve closes smoothly.
  for i = 0; i < 3; i = i + 1 {
    pts.push(pts[i])
  }
  pts
}

///|
fn build_drawing(w : Int, h : Int) -> @t2d.DisplayList {
  let c = @t2d.Canvas::new()
  let fw = Float::from_int(w)
  let fh = Float::from_int(h)
  c.clear(@t2d.Color::from_rgba8(245, 247, 250))
  // Construction grid (thin filled rects).
  for g = 0; g < 16; g = g + 1 {
    let gx = fw * Float::from_int(g) / (16.0 : Float)
    c.draw_rect(
      @t2d.Rect::new(gx, (0.0 : Float), (1.0 : Float), fh),
      @t2d.Paint::fill(@t2d.Color::from_rgba8(210, 218, 228)),
    )
    let gy = fh * Float::from_int(g) / (16.0 : Float)
    c.draw_rect(
      @t2d.Rect::new((0.0 : Float), gy, fw, (1.0 : Float)),
      @t2d.Paint::fill(@t2d.Color::from_rgba8(210, 218, 228)),
    )
  }
  // A large airfoil-like NURBS profile.
  let airfoil : Array[(Double, Double)] = [
    (120.0, 300.0), (180.0, 250.0), (320.0, 235.0), (470.0, 265.0),
    (560.0, 300.0), (470.0, 320.0), (320.0, 330.0), (180.0, 320.0),
    (120.0, 300.0), (150.0, 290.0), (200.0, 285.0),
  ]
  match nurbs_fill_path(airfoil, 96) {
    Some(p) => {
      let g = @t2d.Shader2D::LinearGradient(
        @t2d.Point::new((120.0 : Float), (235.0 : Float)),
        @t2d.Point::new((120.0 : Float), (330.0 : Float)),
        [
          @t2d.GradientStop::new((0.0 : Float), @t2d.Color::from_rgba8(70, 130, 200)),
          @t2d.GradientStop::new((1.0 : Float), @t2d.Color::from_rgba8(30, 70, 130)),
        ],
        @t2d.TileMode::Clamp,
      )
      c.draw_path(p, @t2d.Paint::new(color=@t2d.Color::white(), shader=g))
    }
    None => ()
  }
  // A grid of NURBS bosses / holes.
  let cols = 12
  let rows = 6
  for row = 0; row < rows; row = row + 1 {
    for col = 0; col < cols; col = col + 1 {
      let cx = 70.0 + Double::from_int(col) * 60.0
      let cy = 400.0 + Double::from_int(row) * 32.0
      let ctrl = blob_ctrl(cx, cy, 12.0, 8, 0.3, col * 31 + row * 17 + 7)
      match nurbs_fill_path(ctrl, 48) {
        Some(p) => {
          let shade = 90 + (col * 13 + row * 7) % 120
          c.draw_path(
            p,
            @t2d.Paint::fill(@t2d.Color::from_rgba8(shade, shade + 20, 200 - shade)),
          )
        }
        None => ()
      }
    }
  }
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
fn ssim(a : FixedArray[Byte], b : FixedArray[Byte], w : Int, h : Int) -> Double {
  let c1 = (6.5025 : Double)
  let c2 = (58.5225 : Double)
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
      total = total + (2.0 * ma * mb + c1) * (2.0 * cov + c2) / ((ma * ma + mb * mb + c1) * (va + vb + c2))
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
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("2d/nurbs-2d-cad")
    let show_win = opts.window
    let dev = @exwin_rhi.open_device(opts)
    let w = 800
    let h = 600
    let dl = build_drawing(w, h)

    let compute = @t2d.Renderer2D::new_with_config(
      dev,
      @t2d.RendererConfig::new(mode=@t2d.RenderMode::Compute, enable_gpu_profiler=true),
    )
    let rt_c = dev.create_render_target(w, h, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    compute.render_offscreen(rt_c, dl, clear_color=@t2d.Color::from_rgba8(245, 247, 250))
    let px_c = @exwin_rhi.read_texture(rt_c)
    let st = compute.stats_v2()
    let mut gpu_total = 0.0
    for p in st.pass_timings {
      if p.gpu_us > 0.0 {
        gpu_total = gpu_total + p.gpu_us
      }
    }

    let raster = @t2d.Renderer2D::new(dev)
    let rt_r = dev.create_render_target(w, h, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    raster.render_offscreen(rt_r, dl, clear_color=@t2d.Color::from_rgba8(245, 247, 250))
    let px_r = @exwin_rhi.read_texture(rt_r)
    let s = ssim(px_r, px_c, w, h)
    let err = mae(px_r, px_c)
    println("[2d/nurbs-2d-cad] MAE=\{err} SSIM=\{s} mode=\{compute.last_render_mode()} gpu_us=\{gpu_total}")
    if opts.screenshot != "" {
      opts.capture(w, h, px_c)
      let _ = @image.save_png_rgba("/tmp/nurbs_raster.png", w, h, Bytes::from_array(px_r))
    }
    let errs = dev.validation_errors()
    let ok = compute.last_render_mode() == @t2d.RenderMode::Compute && s >= (0.992 : Double) && errs == 0
    if ok {
      println("[2d/nurbs-2d-cad] OK — NURBS compute path, SSIM \{s} >= 0.992, 0 validation errors")
    } else {
      println("[2d/nurbs-2d-cad] FAIL — SSIM=\{s} errs=\{errs}")
    }

    if show_win {
      let sc = @exwin_rhi.open(
        dev,
        opts,
        depth=true,
        depth_format=@rhi.TextureFormat::Depth24Stencil8,
        clear_color=@t2d.Color::from_rgba8(245, 247, 250).to_clear_color(),
      )
      while @exwin_rhi.next_frame_async(sc) {
        compute.render_swapchain(
          sc,
          @exwin_2d.fit(dl, w, h, sc),
          clear_color=@t2d.Color::from_rgba8(245, 247, 250),
        )
      }
      sc.destroy()
    }
    rt_c.destroy()
    rt_r.destroy()
    compute.destroy()
    raster.destroy()
    dev.destroy()
  } catch {
    err => println("[2d/nurbs-2d-cad] FAIL — \{err}")
  }
}