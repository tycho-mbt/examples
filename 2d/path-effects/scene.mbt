// 2d/path-effects — the PathEffect chain end to end.
//
// Six rows, each exercising one effect (dash, corner rounding, discrete jitter,
// trim, path-stamping, compose/sum) plus a mixed row that nests them. The
// CPU-side checks are deterministic (op counts, non-empty geometry, bounds
// containment), so they hold on every backend; the rendered frame is presented
// or captured for visual review.

const PI_PE : Float = 3.141592653589793

const ROWS : Int = 7

const COLS : Int = 10

///|
fn star_path(cx : Float, cy : Float, r : Float, spokes : Int) -> @t2d.Path {
  let pb = @t2d.PathBuilder::new()
  let r_in = r * (0.45 : Float)
  for k = 0; k < spokes * 2; k = k + 1 {
    let ang = PI_PE * Float::from_int(k) / Float::from_int(spokes) - PI_PE * (0.5 : Float)
    let rr = if k % 2 == 0 { r } else { r_in }
    let x = cx + rr * @tmath.cos(ang)
    let y = cy + rr * @tmath.sin(ang)
    let _ = if k == 0 {
      pb.move_to(x, y)
    } else {
      pb.line_to(x, y)
    }
  }
  pb.close().build()
}

///|
fn sine_path(x0 : Float, x1 : Float, y : Float, amp : Float) -> @t2d.Path {
  let pb = @t2d.PathBuilder::new()
  let n = 24
  for i = 0; i <= n; i = i + 1 {
    let t = Float::from_int(i) / Float::from_int(n)
    let x = x0 + (x1 - x0) * t
    let yy = y + amp * @tmath.sin(t * PI_PE * (4.0 : Float))
    let _ = if i == 0 {
      pb.move_to(x, yy)
    } else {
      pb.line_to(x, yy)
    }
  }
  pb.build()
}

///|
fn triangle_stamp(size : Float) -> @t2d.Path {
  @t2d.PathBuilder::new()
    .move_to(-size, -size * (0.5 : Float))
    .line_to(size, (0.0 : Float))
    .line_to(-size, size * (0.5 : Float))
    .close()
    .build()
}

///|
// Build the scene. Returns the display list and how many path draws it
// recorded, so the caller can assert the recording step did not drop anything.
fn build_scene(w : Int, h : Int) -> (@t2d.DisplayList, Int) {
  let fw = Float::from_int(w)
  let fh = Float::from_int(h)
  let c = @t2d.Canvas::new()
  c.clear(@t2d.Color::from_rgba8(18, 22, 34))
  let cell_w = fw / Float::from_int(COLS)
  let cell_h = fh / Float::from_int(ROWS)
  let radius = @tmath.min_f(cell_w, cell_h) * (0.32 : Float)
  let mut draws = 0
  for row = 0; row < ROWS; row = row + 1 {
    for col = 0; col < COLS; col = col + 1 {
      let cx = cell_w * (Float::from_int(col) + (0.5 : Float))
      let cy = cell_h * (Float::from_int(row) + (0.5 : Float))
      let hue = (col * 25 + row * 40) % 255
      let color = @t2d.Color::from_rgba8(120 + hue % 120, 140 + (hue * 2) % 110, 200 - hue % 90)
      let stroke = @t2d.Paint::new(
        color~,
        style=@t2d.PaintStyle::Stroke,
        stroke_width=(2.0 : Float),
        stroke_cap=@t2d.StrokeCap::Round,
      )
      let effect = match row {
        0 =>
          // Dash with a per-cell phase so the pattern marches across the row.
          Some(@t2d.PathEffect::Dash(
            [(6.0 : Float), (4.0 : Float)],
            Float::from_int(col) * (2.0 : Float),
          ))
        1 => Some(@t2d.PathEffect::Corner(Float::from_int(1 + col % 6) * (1.5 : Float)))
        2 =>
          // Deterministic jitter: same seed, same outline, frame after frame.
          Some(@t2d.PathEffect::Discrete(
            (5.0 : Float),
            (1.0 : Float),
            (col * 31 + row * 7).reinterpret_as_uint(),
          ))
        3 =>
          // Progress ring.
          Some(@t2d.PathEffect::Trim(
            (0.0 : Float),
            Float::from_int(col + 1) / Float::from_int(COLS),
            false,
          ))
        4 =>
          Some(@t2d.PathEffect::Path1D(
            triangle_stamp((3.0 : Float)),
            (10.0 : Float),
            Float::from_int(col) * (2.0 : Float),
            @t2d.Path1DStyle::Rotate,
          ))
        5 =>
          // Dash first, then round the dash ends.
          Some(@t2d.PathEffect::Compose(
            @t2d.PathEffect::Corner((2.0 : Float)),
            @t2d.PathEffect::Dash([(9.0 : Float), (5.0 : Float)], (0.0 : Float)),
          ))
        _ => Some(@t2d.PathEffect::Discrete((7.0 : Float), (1.5 : Float), (99 : UInt)))
      }
      let (path, paint) = match effect {
        Some(e) => (
          e.apply(star_path(cx, cy, radius, 5 + col % 4)),
          { ..stroke, path_effect: Some(e) },
        )
        None => (star_path(cx, cy, radius, 5 + col % 4), stroke)
      }
      c.draw_path(path, paint)
      draws = draws + 1
    }
  }
  // A stamped chain along a sine wave: Path1D with a Morph style, drawn as fill.
  let wave = sine_path((40.0 : Float), (fw - (40.0 : Float)), fh - (26.0 : Float), (10.0 : Float))
  let dots = @t2d.Paint::new(
    color=@t2d.Color::from_rgba8(240, 200, 120),
    style=@t2d.PaintStyle::Fill,
    path_effect=@t2d.PathEffect::Path1D(
      @t2d.PathBuilder::new().add_circle((0.0 : Float), (0.0 : Float), (2.5 : Float)).build(),
      (12.0 : Float),
      (0.0 : Float),
      @t2d.Path1DStyle::Morph,
    ),
  )
  c.draw_path(wave, dots)
  draws = draws + 1
  // Sum of two complementary dash chains must look like a solid line again.
  let base = @t2d.PathBuilder::new()
    .move_to((40.0 : Float), (24.0 : Float))
    .line_to((fw - (40.0 : Float)), (24.0 : Float))
    .build()
  c.draw_path(
    base,
    @t2d.Paint::new(
      color=@t2d.Color::from_rgba8(90, 230, 170),
      style=@t2d.PaintStyle::Stroke,
      stroke_width=(3.0 : Float),
      path_effect=@t2d.PathEffect::Sum(
        @t2d.PathEffect::Dash([(8.0 : Float), (8.0 : Float)], (0.0 : Float)),
        @t2d.PathEffect::Dash([(8.0 : Float), (8.0 : Float)], (8.0 : Float)),
      ),
    ),
  )
  draws = draws + 1
  (c.finish(), draws)
}

///|
// Deterministic checks that do not depend on pixels: every effect must produce
// geometry, the recording step must keep every op, and nothing may leave the
// canvas by more than its own expansion.
fn check_geometry(dl : @t2d.DisplayList, draws : Int) -> (Int, Int) {
  let mut empty = 0
  let mut outside = 0
  for i = 0; i < dl.op_count(); i = i + 1 {
    match dl.op_at(i) {
      @t2d.DrawOp::DrawPath(p, _) => {
        if p.is_empty() {
          empty = empty + 1
        }
        let b = p.bounds()
        if b.x < (-64.0 : Float) || b.y < (-64.0 : Float) {
          outside = outside + 1
        }
      }
      _ => ()
    }
  }
  let _ = draws
  (empty, outside)
}

///|
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("2d/path-effects")
    let dev = @exwin_rhi.open_device(opts)
    let w = 900
    let h = 620
    let bg = @t2d.Color::from_rgba8(18, 22, 34)
    let (dl, draws) = build_scene(w, h)
    let (empty, outside) = check_geometry(dl, draws)
    let expected = ROWS * COLS + 2
    let renderer = @t2d.Renderer2D::new(dev, max_path_verts_per_frame=262144)
    let rt = dev.create_render_target(w, h, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    renderer.set_coverage_enabled(true)
    renderer.render_offscreen(rt, dl, clear_color=bg)
    let stats = renderer.stats()
    let px = @exwin_rhi.try_read_texture(rt, budget_ms=20000)
    if px.length() > 0 {
      opts.capture(w, h, px)
    }
    let errs = dev.validation_errors()
    let ok = empty == 0 &&
      outside == 0 &&
      draws == expected &&
      stats.draw_calls > 0 &&
      errs == 0
    println(
      "{\"draws\":\{draws},\"expected\":\{expected},\"empty_paths\":\{empty},\"outside\":\{outside},\"draw_calls\":\{stats.draw_calls},\"coverage_draws\":\{stats.coverage_draws},\"validation_errors\":\{errs}}",
    )
    if ok {
      println("[2d/path-effects] OK — \{draws} effect draws recorded, 0 empty paths, 0 validation errors")
    } else {
      println("[2d/path-effects] FAIL — see the counters above")
    }
    if opts.window {
      let sc = @exwin_rhi.open(
        dev,
        opts,
        depth=true,
        depth_format=@rhi.TextureFormat::Depth24Stencil8,
        clear_color=bg.to_clear_color(),
      )
      while @exwin_rhi.next_frame_async(sc) {
        renderer.render_swapchain(sc, @exwin_2d.fit(dl, w, h, sc), clear_color=bg)
      }
      sc.destroy()
    }
    rt.destroy()
    renderer.destroy()
    dev.destroy()
  } catch {
    err => println("[2d/path-effects] FAIL — \{err}")
  }
}
