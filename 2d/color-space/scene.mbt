// 2d/color-space — M3 colour-management acceptance example.
//
// Draws four full-width gradients between the same two saturated endpoints
// (warm red -> green), each interpolated in a different gradient space:
// destination/sRGB channel lerp, linear sRGB, Oklab and Oklch. The expected
// midpoint colour of every row is computed on the CPU with
// `GradientColorSpace::interpolate_color` — the exact model the gradient
// shader (`prim2d.frag` grad_mix) mirrors — so the render is a golden test
// of per-gradient interpolation spaces, including the Oklch shortest-arc hue
// sweep. Headless pixel assertions + --screenshot + --window preview.

///|
const CS_W : Int = 640

///|
const CS_H : Int = 420

///|
/// Gradient endpoints (straight sRGB).
let cs_red : @g2d.Color = @g2d.Color::rgb(0.8, 0.05, 0.1)

///|
let cs_green : @g2d.Color = @g2d.Color::rgb(0.1, 0.8, 0.15)

///|
/// Row layout: 4 gradient bands of 64px height with 24px margins.
fn cs_row_rect(index : Int) -> @g2d.Rect {
  @g2d.Rect::new(
    40.0,
    40.0 + Float::from_int(index) * 88.0,
    560.0,
    64.0,
  )
}

///|
fn build_scene(bg : @g2d.Color) -> @g2d.DisplayList {
  let c = @g2d.Canvas::new()
  c.clear(bg)
  let spaces : Array[@g2d.GradientColorSpace] = [
    @g2d.GradientColorSpace::SRGB,
    @g2d.GradientColorSpace::SRGBLinear,
    @g2d.GradientColorSpace::Oklab,
    @g2d.GradientColorSpace::Oklch,
  ]
  for i = 0; i < spaces.length(); i = i + 1 {
    let r = cs_row_rect(i)
    let stops = [
      @g2d.GradientStop::new(0.0, cs_red),
      @g2d.GradientStop::new(1.0, cs_green),
    ]
    let paint = @g2d.Paint::new(
      shader=
        @g2d.Shader2D::LinearGradientIn(
          spaces[i],
          @g2d.Point::new(r.x, r.y + r.height * 0.5),
          @g2d.Point::new(r.right(), r.y + r.height * 0.5),
          stops,
          @g2d.TileMode::Clamp,
        ),
    )
    c.draw_rect(r, paint)
  }
  c.finish()
}

///|
fn px_at(px : FixedArray[Byte], w : Int, x : Int, y : Int) -> (Int, Int, Int, Int) {
  let i = (y * w + x) * 4
  (px[i].to_int(), px[i + 1].to_int(), px[i + 2].to_int(), px[i + 3].to_int())
}

///|
fn close_to(a : Int, b : Int, tol : Int) -> Bool {
  (a - b).abs() <= tol
}

///|
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("2d/color-space")
    let show_win = opts.window
    let dev = @exwin_rhi.open_device(opts)
    let bg = @g2d.Color::from_rgba8(12, 14, 20)
    let renderer = @g2d.Renderer2D::new(dev)
    let rt = dev.create_render_target(CS_W, CS_H, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    let dl = build_scene(bg)
    renderer.render_offscreen(rt, dl, clear_color=bg)
    let px = @exwin_rhi.read_texture(rt)
    opts.capture(CS_W, CS_H, px)

    // Every row's horizontal midpoint must match the CPU interpolation model.
    // Endpoints are exact in every space (asserted below), and the midpoint
    // exercises the full decode -> space -> encode round trip in the shader.
    let spaces : Array[@g2d.GradientColorSpace] = [
      @g2d.GradientColorSpace::SRGB,
      @g2d.GradientColorSpace::SRGBLinear,
      @g2d.GradientColorSpace::Oklab,
      @g2d.GradientColorSpace::Oklch,
    ]
    let mut all_ok = true
    let mut first_bad = -1
    for i = 0; i < spaces.length(); i = i + 1 {
      let r = cs_row_rect(i)
      let mid_x = (r.x + r.width * 0.5).to_int()
      let mid_y = (r.y + r.height * 0.5).to_int()
      let got = px_at(px, CS_W, mid_x, mid_y)
      let want = spaces[i].interpolate_color(@g2d.ColorSpace::SRGB, cs_red, cs_green, 0.5)
      let f = fn(v : Float) -> Int { (v * 255.0 + 0.5).to_int() }
      let er = f(want.r)
      let eg = f(want.g)
      let eb = f(want.b)
      // 8-bit rounding plus GPU/CPU pow rounding differences: 8 units.
      if !close_to(got.0, er, 8) ||
        !close_to(got.1, eg, 8) ||
        !close_to(got.2, eb, 8) ||
        got.3 < 250 {
        all_ok = false
        if first_bad < 0 {
          first_bad = i
        }
      }
      // The left edge is the exact source colour, the right edge the exact
      // destination colour, regardless of interpolation space.
      let left = px_at(px, CS_W, (r.x + 2.0).to_int(), mid_y)
      let right = px_at(px, CS_W, (r.right() - 3.0).to_int(), mid_y)
      let fs = f(cs_red.r)
      if !close_to(left.0, fs, 6) || !close_to(left.1, f(cs_red.g), 6) {
        all_ok = false
        if first_bad < 0 {
          first_bad = i
        }
      }
      if !close_to(right.1, f(cs_green.g), 6) || !close_to(right.2, f(cs_green.b), 6) {
        all_ok = false
        if first_bad < 0 {
          first_bad = i
        }
      }
    }
    // The Oklab midpoint must genuinely differ from the sRGB channel midpoint
    // (the whole point of interpolation spaces): if the shader ignored the
    // space the rows would be identical.
    let srgb_mid = px_at(px, CS_W, 320, (cs_row_rect(0).y + 32.0).to_int())
    let oklab_mid = px_at(px, CS_W, 320, (cs_row_rect(2).y + 32.0).to_int())
    let spaces_differ = (srgb_mid.0 - oklab_mid.0).abs() > 4 ||
      (srgb_mid.1 - oklab_mid.1).abs() > 4

    let errs = dev.validation_errors()
    rt.destroy()
    if all_ok && spaces_differ && errs == 0 {
      println(
        "[2d/color-space] OK — sRGB/linear/Oklab/Oklch gradient interpolation matches the CPU model, endpoints exact, spaces genuinely differ, 0 validation errors",
      )
    } else {
      println(
        "[2d/color-space] FAIL — ok=\{all_ok} first_bad=\{first_bad} spaces_differ=\{spaces_differ} errs=\{errs}",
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
        renderer.render_swapchain(sc, @exwin_2d.fit(dl, CS_W, CS_H, sc), clear_color=bg)
      }
      sc.destroy()
    }

    renderer.destroy()
    dev.destroy()
  } catch {
    err => println("[2d/color-space] FAIL — \{err}")
  }
}
