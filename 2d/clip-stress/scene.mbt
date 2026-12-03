// 2D clip-stress: the three clip levels the renderer distinguishes -- hardware
// scissor, one analytic rounded rect, and depth/stencil paths -- nested inside
// each other, plus `ClipOp::Difference`, a hard rounded clip, a blurred group
// layer, an empty clip subtree, and twenty-four nested rect clips.
//
// Everything is drawn into one 800x600 offscreen target (the canonical example
// frame from `exwin.Options`) and sampled afterwards, so a regression in clip
// bookkeeping, in coverage shrinking or in subtree culling shows up as a
// specific check failure rather than a screenshot diff. The pass-graph counters
// are printed too: the layer under the empty clip must be culled, not allocated.

///|
const W : Int = 800
///|
const H : Int = 600

///|
fn pix_at(p : FixedArray[Byte], x : Int, y : Int) -> (Int, Int, Int) {
  let i = (y * W + x) * 4
  (p[i].to_int(), p[i + 1].to_int(), p[i + 2].to_int())
}

///|
fn near_rgb(
  p : FixedArray[Byte],
  x : Int,
  y : Int,
  r : Int,
  g : Int,
  b : Int,
  tol : Int,
) -> Bool {
  let (pr, pg, pb) = pix_at(p, x, y)
  let dr = pr - r
  let dg = pg - g
  let db = pb - b
  dr >= -tol && dr <= tol && dg >= -tol && dg <= tol && db >= -tol && db <= tol
}

///|
fn build_scene(bg : @g2d.Color) -> @g2d.DisplayList {
  let c = @g2d.Canvas::new()
  c.clear(bg)
  let red = @g2d.Color::from_rgba8(220, 64, 72)
  let green = @g2d.Color::from_rgba8(64, 200, 120)
  let blue = @g2d.Color::from_rgba8(72, 128, 240)
  let magenta = @g2d.Color::from_rgba8(210, 70, 200)
  let cyan = @g2d.Color::from_rgba8(60, 210, 220)
  let orange = @g2d.Color::from_rgba8(250, 150, 60)
  let amber = @g2d.Color::from_rgba8(240, 190, 70)
  let teal = @g2d.Color::from_rgba8(40, 220, 190)
  let white = @g2d.Color::white()
  let full = @g2d.Rect::new((0.0 : Float), (0.0 : Float), Float::from_int(W), Float::from_int(H))

  // A. scissor -> analytic rrect -> stencil circle, three nested clip levels.
  let outer = @g2d.Rect::new((40.0 : Float), (40.0 : Float), (300.0 : Float), (300.0 : Float))
  let rrect = @g2d.RRect::uniform(
    @g2d.Rect::new((70.0 : Float), (70.0 : Float), (240.0 : Float), (240.0 : Float)),
    (60.0 : Float),
  )
  let circle = @g2d.PathBuilder::new()
    .add_circle((190.0 : Float), (190.0 : Float), (75.0 : Float))
    .build()
  c.draw_rect(outer, @g2d.Paint::fill(red))
  let _ = c.save()
  c.clip_rect(outer)
  let _ = c.save()
  c.clip_rrect(rrect)
  c.draw_rect(outer, @g2d.Paint::fill(green))
  let _ = c.save()
  c.clip_path(circle)
  c.draw_rect(outer, @g2d.Paint::fill(blue))
  c.restore()
  c.restore()
  c.restore()

  // B. `Difference` cuts a hole out of the current clip.
  let region = @g2d.Rect::new((400.0 : Float), (40.0 : Float), (360.0 : Float), (160.0 : Float))
  let hole = @g2d.Rect::new((500.0 : Float), (80.0 : Float), (120.0 : Float), (80.0 : Float))
  let _ = c.save()
  c.clip_rect(region)
  c.draw_rect(region, @g2d.Paint::fill(magenta))
  c.clip_rect(hole, op=@g2d.ClipOp::Difference)
  c.draw_rect(region, @g2d.Paint::fill(cyan))
  c.restore()

  // C1. Analytic ClipRRect over a plain fill: the rounded corner is hard.
  let rounded = @g2d.Rect::new((400.0 : Float), (240.0 : Float), (360.0 : Float), (120.0 : Float))
  let _ = c.save()
  c.clip_rrect(@g2d.RRect::uniform(rounded, (50.0 : Float)))
  c.draw_rect(rounded, @g2d.Paint::fill(orange))
  c.restore()

  // C2. Blurred group layer under a rect clip. The layer keeps its own pass and
  //     its coverage is the content grown by the blur's reach, so the halo is
  //     not clipped away -- but it still stops at three sigma.
  let panel = @g2d.Rect::new((400.0 : Float), (400.0 : Float), (360.0 : Float), (160.0 : Float))
  let inner = @g2d.Rect::new((460.0 : Float), (440.0 : Float), (240.0 : Float), (80.0 : Float))
  let _ = c.save()
  c.clip_rect(panel)
  let _ = c.save_layer(
    bounds=panel,
    paint=@g2d.Paint::new(
      image_filter=@g2d.ImageFilter::Blur((6.0 : Float), (6.0 : Float), @g2d.TileMode::Clamp, None),
    ),
  )
  c.draw_rect(inner, @g2d.Paint::fill(amber))
  c.restore()
  c.restore()

  // D. Twenty-four nested rect clips: only the innermost region gets painted.
  let _ = c.save()
  for i = 0; i < 24; i = i + 1 {
    let k = Float::from_int(i)
    c.clip_rect(
      @g2d.Rect::new(
        (40.0 : Float) + k * (2.0 : Float),
        (380.0 : Float) + k * (2.0 : Float),
        (300.0 : Float) - k * (4.0 : Float),
        (180.0 : Float) - k * (4.0 : Float),
      ),
    )
  }
  c.draw_rect(full, @g2d.Paint::fill(teal))
  c.restore()

  // E. Empty clip: nothing inside may reach the target.
  let _ = c.save()
  c.clip_rect(@g2d.Rect::new((0.0 : Float), (0.0 : Float), (0.0 : Float), (0.0 : Float)))
  c.draw_rect(full, @g2d.Paint::fill(white))
  c.restore()

  // F. A layer whose clip intersection is empty: the whole subtree is culled at
  //    graph-build time, so no render target is ever acquired for it.
  let _ = c.save()
  c.clip_rect(@g2d.Rect::new((0.0 : Float), (0.0 : Float), (0.0 : Float), (0.0 : Float)))
  let _ = c.save_layer(
    bounds=@g2d.Rect::new((0.0 : Float), (0.0 : Float), (80.0 : Float), (80.0 : Float)),
    paint=@g2d.Paint::new(
      image_filter=@g2d.ImageFilter::Blur((4.0 : Float), (4.0 : Float), @g2d.TileMode::Clamp, None),
    ),
  )
  c.draw_rect(
    @g2d.Rect::new((0.0 : Float), (0.0 : Float), (80.0 : Float), (80.0 : Float)),
    @g2d.Paint::fill(white),
  )
  c.restore()
  c.restore()
  c.finish()
}

///|
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("2d/clip-stress")
    let show_win = opts.window
    let dev = @exwin_rhi.open_device(opts)
    let bg = @g2d.Color::from_rgba8(10, 12, 18)
    let renderer = @g2d.Renderer2D::new(dev)
    let rt = dev.create_render_target(W, H, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    let dl = build_scene(bg)
    renderer.render_offscreen(rt, dl, clear_color=bg)
    let px = @exwin_rhi.read_texture(rt)
    let st = renderer.stats()
    opts.capture(W, H, px)

    // A: blue inside the circle, green between circle and rrect, red outside it.
    let nested_center = near_rgb(px, 190, 190, 72, 128, 240, 8)
    let nested_ring = near_rgb(px, 100, 100, 64, 200, 120, 8)
    let nested_corner = near_rgb(px, 50, 50, 220, 64, 72, 8)
    // B: the Difference hole keeps magenta, the rest is repainted cyan.
    let diff_hole = near_rgb(px, 560, 120, 210, 70, 200, 8)
    let diff_ring = near_rgb(px, 420, 60, 60, 210, 220, 8)
    // C1: a hard rounded clip leaves the panel corner untouched.
    let round_center = near_rgb(px, 580, 300, 250, 150, 60, 8)
    let round_corner = near_rgb(px, 404, 244, 10, 12, 18, 4)
    // C2: the blurred layer is solid at its centre, and its halo stops at the
    //     coverage the filter's reach produced instead of painting the panel.
    let blur_center = near_rgb(px, 580, 480, 240, 190, 70, 8)
    let blur_outside = near_rgb(px, 405, 405, 10, 12, 18, 4)
    // D: only the innermost of the 24 nested clips is painted.
    let deep_center = near_rgb(px, 190, 470, 40, 220, 190, 8)
    let deep_outside = near_rgb(px, 44, 384, 10, 12, 18, 4)
    // E/F: an empty clip subtree never reaches the target.
    let empty_clip = near_rgb(px, 10, 590, 10, 12, 18, 4)
    let empty_layer = near_rgb(px, 10, 10, 10, 12, 18, 4)
    // The blurred panel is one sub-pass; the empty-clip layer is culled and must
    // not have been allocated.
    let graph_ok = st.pass_nodes >= 2 && st.culled_passes >= 1 && st.elided_layers == 0

    let errs = dev.validation_errors()
    println(
      "{\"nested\":\{nested_center},\"ring\":\{nested_ring},\"corner\":\{nested_corner},\"diff_hole\":\{diff_hole},\"diff_ring\":\{diff_ring},\"round_center\":\{round_center},\"round_corner\":\{round_corner},\"blur_center\":\{blur_center},\"blur_outside\":\{blur_outside},\"deep_center\":\{deep_center},\"deep_outside\":\{deep_outside},\"empty_clip\":\{empty_clip},\"empty_layer\":\{empty_layer},\"pass_nodes\":\{st.pass_nodes},\"culled_passes\":\{st.culled_passes},\"elided\":\{st.elided_layers},\"errors\":\{errs}}",
    )
    let ok = nested_center &&
      nested_ring &&
      nested_corner &&
      diff_hole &&
      diff_ring &&
      round_center &&
      round_corner &&
      blur_center &&
      blur_outside &&
      deep_center &&
      deep_outside &&
      empty_clip &&
      empty_layer &&
      graph_ok &&
      errs == 0
    if ok {
      println(
        "[2d/clip-stress] OK — scissor/analytic/stencil nesting, Difference hole, hard rounded clip, blurred layer coverage, 24-deep clips, empty subtree culled (\{st.culled_passes}) of \{st.pass_nodes} passes, 0 validation errors",
      )
    } else {
      println(
        "[2d/clip-stress] FAIL — nested=\{nested_center} ring=\{nested_ring} corner=\{nested_corner} diff_hole=\{diff_hole} diff_ring=\{diff_ring} round_center=\{round_center} round_corner=\{round_corner} blur_center=\{blur_center} blur_outside=\{blur_outside} deep_center=\{deep_center} deep_outside=\{deep_outside} empty_clip=\{empty_clip} empty_layer=\{empty_layer} passes=\{st.pass_nodes} culled=\{st.culled_passes} elided=\{st.elided_layers} errs=\{errs}",
      )
    }

    if show_win {
      let sc = @exwin_rhi.open(
        dev,
        opts,
        depth=true,
        depth_format=@rhi.TextureFormat::Depth24Stencil8,
        clear_color=bg.to_clear_color(),
      )
      while @exwin_rhi.next_frame_async(sc) {
        renderer.render_swapchain(sc, @exwin_2d.fit(dl, W, H, sc), clear_color=bg)
      }
      sc.destroy()
    }

    rt.destroy()
    renderer.destroy()
    dev.destroy()
  } catch {
    err => println("[2d/clip-stress] FAIL — \{err}")
  }
}
