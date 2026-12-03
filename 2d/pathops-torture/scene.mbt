// 2d/pathops-torture — boolean ops over deliberately hostile geometry.
//
// Every pair of shapes is combined with all five ops and each result is verified
// against the *definition* of the op rather than against a golden path: a grid of
// sample points is classified by the inputs (`Path::contains`) and by the result,
// and the two must agree everywhere except for samples that land within a pixel
// of a boundary (where polygonal approximation legitimately differs).
//
// The check is CPU-only and deterministic, so it runs identically on every
// backend; the frame is rendered afterwards for visual review.

const PI_TO : Float = 3.141592653589793

const GRID : Int = 96

const BOUNDARY_SLOP : Float = 0.75

///|
struct OpCase {
  name : String
  op : @t2d.PathOp
}

///|
fn star(cx : Float, cy : Float, r : Float, spokes : Int, phase : Float) -> @t2d.Path {
  let pb = @t2d.PathBuilder::new()
  let r_in = r * (0.45 : Float)
  for k = 0; k < spokes * 2; k = k + 1 {
    let ang = PI_TO * Float::from_int(k) / Float::from_int(spokes) + phase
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
// Five-lobed self-intersecting star polygon (every 2nd vertex connected):
// winding is 2 in the middle, which is exactly what NonZero is for.
fn pentagram(cx : Float, cy : Float, r : Float) -> @t2d.Path {
  let pb = @t2d.PathBuilder::new()
  for k = 0; k < 5; k = k + 1 {
    let idx = (k * 2) % 5
    let ang = PI_TO * (0.5 : Float) +
      Float::from_int(idx) * (PI_TO * (0.4 : Float))
    let x = cx + r * @tmath.cos(ang)
    let y = cy + r * @tmath.sin(ang)
    let _ = if k == 0 {
      pb.move_to(x, y)
    } else {
      pb.line_to(x, y)
    }
  }
  pb.close().build()
}

///|
fn bowtie(cx : Float, cy : Float, r : Float) -> @t2d.Path {
  @t2d.PathBuilder::new()
    .move_to(cx - r, cy - r)
    .line_to(cx + r, cy + r)
    .line_to(cx + r, cy - r)
    .line_to(cx - r, cy + r)
    .close()
    .build()
}

///|
fn ring(cx : Float, cy : Float, r : Float) -> @t2d.Path {
  @t2d.PathBuilder::new()
    .add_circle(cx, cy, r)
    .add_circle(cx, cy, r * (0.55 : Float))
    .build(fill_rule=@t2d.FillRule::EvenOdd)
}

///|
fn blobs() -> Array[(@t2d.Path, String)] {
  [
    (
      @t2d.PathBuilder::new()
      .add_rect(@t2d.Rect::new((30.0 : Float), (30.0 : Float), (150.0 : Float), (110.0 : Float)))
      .build(),
      "rect",
    ),
    (star((110.0 : Float), (90.0 : Float), (70.0 : Float), 7, (0.2 : Float)), "star7"),
    (pentagram((110.0 : Float), (90.0 : Float), (75.0 : Float)), "pentagram"),
    (bowtie((110.0 : Float), (90.0 : Float), (60.0 : Float)), "bowtie"),
    (ring((110.0 : Float), (90.0 : Float), (65.0 : Float)), "ring"),
    (
      @t2d.PathBuilder::new()
      .add_rrect(
        @t2d.RRect::uniform(
          @t2d.Rect::new((50.0 : Float), (35.0 : Float), (130.0 : Float), (100.0 : Float)),
          (24.0 : Float),
        ),
      )
      .build(),
      "rrect",
    ),
  ]
}

///|
fn op_cases() -> Array[OpCase] {
  [
    { name: "union", op: @t2d.PathOp::Union },
    { name: "intersect", op: @t2d.PathOp::Intersect },
    { name: "difference", op: @t2d.PathOp::Difference },
    { name: "xor", op: @t2d.PathOp::Xor },
    { name: "reverse", op: @t2d.PathOp::ReverseDifference },
  ]
}

///|
fn expected_membership(in_a : Bool, in_b : Bool, op : @t2d.PathOp) -> Bool {
  match op {
    @t2d.PathOp::Union => in_a || in_b
    @t2d.PathOp::Intersect => in_a && in_b
    @t2d.PathOp::Difference => in_a && !in_b
    @t2d.PathOp::Xor => in_a != in_b
    @t2d.PathOp::ReverseDifference => in_b && !in_a
  }
}

///|
// Distance from a point to the nearest edge of any of the input paths, used to
// ignore samples that sit on a boundary where a polygonal result may legally
// land on the other side.
fn near_boundary(
  paths : Array[@t2d.Path],
  x : Float,
  y : Float,
  slop : Float,
) -> Bool {
  for p in paths {
    let contours = @t2d.flatten_path_contours(p, @t2d.Matrix3::identity(), tolerance=(0.2 : Float))
    for pair in contours {
      let pts = pair.0
      let n = pts.length()
      if n < 2 {
        continue
      }
      let seg_count = if pair.1 { n } else { n - 1 }
      for i = 0; i < seg_count; i = i + 1 {
        let a = pts[i]
        let b = pts[(i + 1) % n]
        let dx = b.x - a.x
        let dy = b.y - a.y
        let len2 = dx * dx + dy * dy
        if len2 < (1.0e-6 : Float) {
          continue
        }
        let t = @tmath.clamp_f(
          ((x - a.x) * dx + (y - a.y) * dy) / len2,
          (0.0 : Float),
          (1.0 : Float),
        )
        let px = a.x + dx * t
        let py = a.y + dy * t
        let ddx = x - px
        let ddy = y - py
        if ddx * ddx + ddy * ddy <= slop * slop {
          return true
        }
      }
    }
  }
  false
}

///|
struct OpStats {
  mut cases : Int
  mut checks : Int
  mut mismatches : Int
  mut empty_results : Int
  mut self_intersecting : Int
}

///|
fn verify(a : @t2d.Path, b : @t2d.Path) -> OpStats {
  let stats : OpStats = { cases: 0, checks: 0, mismatches: 0, empty_results: 0, self_intersecting: 0 }
  let slop = BOUNDARY_SLOP
  for c in op_cases() {
    stats.cases = stats.cases + 1
    let result = match a.op(b, c.op) {
      Some(r) => r
      None => @t2d.PathBuilder::new().build()
    }
    if result.is_empty() {
      stats.empty_results = stats.empty_results + 1
    }
    if result.has_self_intersection() {
      stats.self_intersecting = stats.self_intersecting + 1
    }
    let box = a.bounds().union(b.bounds())
    for gy = 0; gy < GRID; gy = gy + 1 {
      for gx = 0; gx < GRID; gx = gx + 1 {
        let x = box.x + box.width * (Float::from_int(gx) + (0.5 : Float)) /
          Float::from_int(GRID)
        let y = box.y + box.height * (Float::from_int(gy) + (0.5 : Float)) /
          Float::from_int(GRID)
        let want = expected_membership(a.contains(x, y), b.contains(x, y), c.op)
        let got = result.contains(x, y)
        stats.checks = stats.checks + 1
        if want != got {
          if !near_boundary([a, b], x, y, slop) {
            stats.mismatches = stats.mismatches + 1
          }
        }
      }
    }
  }
  stats
}

///|
fn build_scene(w : Int, h : Int) -> @t2d.DisplayList {
  let c = @t2d.Canvas::new()
  c.clear(@t2d.Color::from_rgba8(16, 18, 26))
  let shapes = blobs()
  let cols = 4
  let cw = Float::from_int(w) / Float::from_int(cols)
  let ch = Float::from_int(h) / Float::from_int(2)
  for i = 0; i < shapes.length(); i = i + 1 {
    let (p, name) = shapes[i]
    let cell_x = Float::from_int(i % cols) * cw
    let cell_y = Float::from_int(i / cols) * ch
    // All source shapes live in the same absolute region, so every cell gets
    // its content re-centered by the same delta as the shape it shows.
    let bb = p.bounds()
    let dx = cell_x + cw * (0.5 : Float) - (bb.x + bb.width * (0.5 : Float))
    let dy = cell_y + ch * (0.5 : Float) - (bb.y + bb.height * (0.5 : Float))
    let tint = 90 + (i * 47) % 140
    c.draw_path(
      p.translated(dx, dy),
      @t2d.Paint::new(
        color=@t2d.Color::from_rgba8(tint, 200 - tint % 90, 210),
        style=@t2d.PaintStyle::Stroke,
        stroke_width=(1.5 : Float),
      ),
    )
    let _ = name
    // The same cell's fill is this shape combined with the next, cycling ops.
    let next = shapes[(i + 1) % shapes.length()].0
    let op = op_cases()[i % 5].op
    match p.op(next, op) {
      Some(combined) =>
        c.draw_path(
          combined.translated(dx, dy),
          @t2d.Paint::fill(@t2d.Color::from_rgba8(240, 180, 90).with_alpha((0.35 : Float))),
        )
      None => ()
    }
  }
  c.finish()
}

///|
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("2d/pathops-torture")
    let dev = @exwin_rhi.open_device(opts)
    let w = 900
    let h = 620
    let bg = @t2d.Color::from_rgba8(16, 18, 26)
    // Full pairwise torture: 6 shapes x 6 shapes x 5 ops.
    let shapes = blobs()
    let total : OpStats = {
      cases: 0,
      checks: 0,
      mismatches: 0,
      empty_results: 0,
      self_intersecting: 0,
    }
    for i = 0; i < shapes.length(); i = i + 1 {
      for j = 0; j < shapes.length(); j = j + 1 {
        let s = verify(shapes[i].0, shapes[j].0)
        total.cases = total.cases + s.cases
        total.checks = total.checks + s.checks
        total.mismatches = total.mismatches + s.mismatches
        total.empty_results = total.empty_results + s.empty_results
        total.self_intersecting = total.self_intersecting + s.self_intersecting
      }
    }
    let ratio = if total.checks == 0 {
      0.0
    } else {
      total.mismatches.to_double() / total.checks.to_double()
    }
    println(
      "{\"cases\":\{total.cases},\"samples\":\{total.checks},\"mismatches\":\{total.mismatches},\"mismatch_ratio\":\{ratio},\"empty_results\":\{total.empty_results},\"self_intersecting\":\{total.self_intersecting}}",
    )
    let dl = build_scene(w, h)
    let renderer = @t2d.Renderer2D::new(dev, max_path_verts_per_frame=262144)
    let rt = dev.create_render_target(w, h, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    renderer.render_offscreen(rt, dl, clear_color=bg)
    let px = @exwin_rhi.try_read_texture(rt, budget_ms=20000)
    if px.length() > 0 {
      opts.capture(w, h, px)
    }
    let errs = dev.validation_errors()
    // The tolerance is deliberately generous: samples within a pixel of an edge
    // are already excluded, so anything above 1% means the engine disagrees with
    // its own definition somewhere.
    let ok = ratio <= 0.01 && errs == 0
    if ok {
      println(
        "[2d/pathops-torture] OK — \{total.cases} op cases, \{total.checks} samples, mismatch ratio \{ratio}, 0 validation errors",
      )
    } else {
      println(
        "[2d/pathops-torture] FAIL — mismatch ratio \{ratio}, \{total.self_intersecting} self-intersecting results, \{errs} validation errors",
      )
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
    err => println("[2d/pathops-torture] FAIL — \{err}")
  }
}
