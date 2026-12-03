// 2d/blend-modes — M3 compositing acceptance example.
//
// Renders a 29-cell grid covering the full BlendMode2D set: every cell
// composites the same opaque source circle over the same opaque destination
// with one blend mode (hardware modes ride the fixed-function pipeline,
// programmable modes route through the advanced-blend pass). The expected
// pixel for every cell is computed on the CPU with the W3C reference model
// (`BlendMode2D::blend_premul`), turning the whole grid into a golden test
// of the two-tier blend strategy.
//
// A second strip exercises the ImageFilter DAG end to end: Dilate / Erode
// morphology, a Compose(Offset, Blur) chain and a ColorFilter::Table LUT.
// Headless pixel assertions + --screenshot <path> + --window preview.

///|
const BM_W : Int = 800

///|
const BM_H : Int = 620

///|
/// Destination colour behind every grid cell (opaque slate blue).
let bm_dst : @t2d.Color = @t2d.Color::rgb(0.35, 0.55, 0.78)

///|
/// Source circle colour in every grid cell (opaque warm red).
let bm_src : @t2d.Color = @t2d.Color::rgb(0.85, 0.3, 0.55)

///|
fn bm_all_modes() -> Array[@t2d.BlendMode2D] {
  [
    @t2d.BlendMode2D::Clear,
    @t2d.BlendMode2D::Src,
    @t2d.BlendMode2D::Dst,
    @t2d.BlendMode2D::SrcOver,
    @t2d.BlendMode2D::DstOver,
    @t2d.BlendMode2D::SrcIn,
    @t2d.BlendMode2D::DstIn,
    @t2d.BlendMode2D::SrcOut,
    @t2d.BlendMode2D::DstOut,
    @t2d.BlendMode2D::SrcAtop,
    @t2d.BlendMode2D::DstAtop,
    @t2d.BlendMode2D::Xor,
    @t2d.BlendMode2D::Plus,
    @t2d.BlendMode2D::Modulate,
    @t2d.BlendMode2D::Multiply,
    @t2d.BlendMode2D::Screen,
    @t2d.BlendMode2D::Overlay,
    @t2d.BlendMode2D::Darken,
    @t2d.BlendMode2D::Lighten,
    @t2d.BlendMode2D::ColorDodge,
    @t2d.BlendMode2D::ColorBurn,
    @t2d.BlendMode2D::HardLight,
    @t2d.BlendMode2D::SoftLight,
    @t2d.BlendMode2D::Difference,
    @t2d.BlendMode2D::Exclusion,
    @t2d.BlendMode2D::Hue,
    @t2d.BlendMode2D::Saturation,
    @t2d.BlendMode2D::Color,
    @t2d.BlendMode2D::Luminosity,
  ]
}

///|
/// Cell rect for grid slot `index` (6 columns, 130x115 cells).
fn bm_cell(index : Int) -> @t2d.Rect {
  let cols = 6
  let cw : Float = 130.0
  let ch : Float = 115.0
  let x : Float = 10.0 + Float::from_int(index % cols) * cw
  let y : Float = 10.0 + Float::from_int(index / cols) * ch
  @t2d.Rect::new(x + 8.0, y + 8.0, cw - 24.0, ch - 20.0)
}

///|
/// Circle centre of a cell (the assertion sample point).
fn bm_cell_center(index : Int) -> (Int, Int) {
  let r = bm_cell(index)
  (
    (r.x + r.width * (0.5 : Float)).to_int(),
    (r.y + r.height * (0.5 : Float)).to_int(),
  )
}

///|
fn build_grid_scene(bg : @t2d.Color) -> @t2d.DisplayList {
  let c = @t2d.Canvas::new()
  c.clear(bg)
  let modes = bm_all_modes()
  for i = 0; i < modes.length(); i = i + 1 {
    let r = bm_cell(i)
    // Destination: opaque rect across the whole cell.
    c.draw_rect(r, @t2d.Paint::fill(bm_dst))
    // Source: opaque circle in the middle, blended with `mode`.
    let (cx, cy) = bm_cell_center(i)
    let paint = @t2d.Paint::new(color=bm_src, blend_mode=modes[i])
    c.draw_circle(
      @t2d.Point::new((Float::from_int(cx) : Float), (Float::from_int(cy) : Float)),
      24.0,
      paint,
    )
  }
  c.finish()
}

///|
fn build_dilate_scene(bg : @t2d.Color) -> @t2d.DisplayList {
  let c = @t2d.Canvas::new()
  c.clear(bg)
  let _ = c.save_layer(
    bounds=@t2d.Rect::new(8.0, 8.0, 40.0, 40.0),
    paint=@t2d.Paint::new(image_filter=@t2d.ImageFilter::dilate(4.0, 4.0)),
  )
  c.draw_rect(
    @t2d.Rect::new(12.0, 12.0, 32.0, 32.0),
    @t2d.Paint::fill(@t2d.Color::from_rgba8(240, 200, 60)),
  )
  c.restore()
  c.finish()
}

///|
fn build_erode_scene(bg : @t2d.Color) -> @t2d.DisplayList {
  let c = @t2d.Canvas::new()
  c.clear(bg)
  let _ = c.save_layer(
    bounds=@t2d.Rect::new(8.0, 8.0, 40.0, 40.0),
    paint=@t2d.Paint::new(image_filter=@t2d.ImageFilter::erode(4.0, 4.0)),
  )
  c.draw_rect(
    @t2d.Rect::new(12.0, 12.0, 32.0, 32.0),
    @t2d.Paint::fill(@t2d.Color::from_rgba8(60, 200, 120)),
  )
  c.restore()
  c.finish()
}

///|
fn build_compose_scene(bg : @t2d.Color) -> @t2d.DisplayList {
  let c = @t2d.Canvas::new()
  c.clear(bg)
  let chain = @t2d.ImageFilter::Compose(
    @t2d.ImageFilter::offset(14.0, 0.0),
    @t2d.ImageFilter::blur(3.0, 3.0),
  )
  let _ = c.save_layer(
    bounds=@t2d.Rect::new(0.0, 0.0, 60.0, 56.0),
    paint=@t2d.Paint::new(image_filter=chain),
  )
  c.draw_rect(
    @t2d.Rect::new(12.0, 16.0, 36.0, 24.0),
    @t2d.Paint::fill(@t2d.Color::from_rgba8(210, 120, 240)),
  )
  c.restore()
  c.finish()
}

///|
fn build_table_scene(bg : @t2d.Color) -> @t2d.DisplayList {
  let c = @t2d.Canvas::new()
  c.clear(bg)
  // Invert R/G/B, keep alpha: 255 - x across the 256-entry ramp.
  let ramp : Array[Byte] = []
  for i = 0; i < 256; i = i + 1 {
    ramp.push((255 - i).to_byte())
  }
  let inv = Bytes::from_array(ramp)
  let _ = c.save_layer(
    bounds=@t2d.Rect::new(0.0, 0.0, 48.0, 48.0),
    paint=@t2d.Paint::new(
      color_filter=@t2d.ColorFilter::Table(inv, inv, inv, Bytes::make(256, b'\xff')),
    ),
  )
  c.draw_rect(
    @t2d.Rect::new(8.0, 8.0, 32.0, 32.0),
    @t2d.Paint::fill(@t2d.Color::from_rgba8(30, 60, 200)),
  )
  c.restore()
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
/// Expected premultiplied 8-bit output of compositing `src` over `dst`,
/// straight from the CPU reference model.
fn expected_premul_rgba8(
  src : @t2d.Color,
  dst : @t2d.Color,
  mode : @t2d.BlendMode2D,
) -> (Int, Int, Int, Int) {
  let r = mode.blend_premul(src, dst)
  let f = fn(v : Float) -> Int { (v * 255.0 + 0.5).to_int() }
  (f(r.r), f(r.g), f(r.b), f(r.a))
}

///|
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("2d/blend-modes")
    let show_win = opts.window
    let dev = @exwin_rhi.open_device(opts)
    let bg = @t2d.Color::from_rgba8(12, 14, 20)
    let renderer = @t2d.Renderer2D::new(dev)

    // --- 29-mode grid ---
    let rt = dev.create_render_target(BM_W, BM_H, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    let dl = build_grid_scene(bg)
    renderer.render_offscreen(rt, dl, clear_color=bg)
    // The grid exercises 17 hardware blend pipeline variants plus the
    // advanced-blend pass in a single frame. On a software WebGPU renderer
    // (SwiftShader) each variant pays a one-off shader compilation on first
    // draw, so the frame can take ~2 minutes; the readback copy queues behind
    // it. Real GPUs compile in milliseconds. Give this heaviest 2D scene a
    // generous ceiling (the DAG readbacks below use the default).
    let px = @exwin_rhi.read_texture(rt, budget_ms=180000)
    opts.capture(BM_W, BM_H, px)

    // Every cell centre must match the CPU reference model. 8-bit rounding
    // gives the hardware paths a little slack; the advanced modes run one
    // extra unpremul/premul round trip through the offscreen path.
    let modes = bm_all_modes()
    let mut grid_ok = true
    let mut first_bad = -1
    for i = 0; i < modes.length(); i = i + 1 {
      let (cx, cy) = bm_cell_center(i)
      let (r, g, b, a) = px_at(px, BM_W, cx, cy)
      let (er, eg, eb, ea) = expected_premul_rgba8(bm_src, bm_dst, modes[i])
      let tol = if modes[i].is_hardware_blended() { 6 } else { 14 }
      if !close_to(r, er, tol) ||
        !close_to(g, eg, tol) ||
        !close_to(b, eb, tol) ||
        !close_to(a, ea, tol) {
        grid_ok = false
        if first_bad < 0 {
          first_bad = i
        }
      }
    }

    // --- DAG strip ---
    let mut dag_ok = true
    let rt_d = dev.create_render_target(56, 56, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    renderer.render_offscreen(rt_d, build_dilate_scene(bg), clear_color=bg)
    let dp = @exwin_rhi.read_texture(rt_d)
    // 4px dilation: a point 2px outside the original rect is now filled,
    // and the centre is untouched.
    let d_out = px_at(dp, 56, 9, 28)
    let d_center = px_at(dp, 56, 28, 28)
    if !(d_out.0 > 150 && d_out.1 > 120 && d_center.0 > 150 && d_center.1 > 120) {
      dag_ok = false
    }
    rt_d.destroy()

    let rt_e = dev.create_render_target(56, 56, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    renderer.render_offscreen(rt_e, build_erode_scene(bg), clear_color=bg)
    let ep = @exwin_rhi.read_texture(rt_e)
    // 4px erosion: the point 2px inside the original edge is eaten away,
    // the centre survives.
    let e_edge = px_at(ep, 56, 14, 28)
    let e_center = px_at(ep, 56, 28, 28)
    if !(e_edge.0 < 40 && e_edge.1 < 40 && e_center.1 > 150 && e_center.2 > 80) {
      dag_ok = false
    }
    rt_e.destroy()

    let rt_c = dev.create_render_target(80, 70, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    renderer.render_offscreen(rt_c, build_compose_scene(bg), clear_color=bg)
    let cp = @exwin_rhi.read_texture(rt_c)
    // The blurred content moved +14px in x: the original rect is now empty
    // at its left edge and softly filled at the shifted position.
    let c_old = px_at(cp, 80, 14, 28)
    let c_new = px_at(cp, 80, 38, 28)
    if !(c_old.0 < 40 && c_old.1 < 40 && c_new.0 > 150 && c_new.2 > 180) {
      dag_ok = false
    }
    rt_c.destroy()

    let rt_t = dev.create_render_target(56, 56, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    renderer.render_offscreen(rt_t, build_table_scene(bg), clear_color=bg)
    let tp = @exwin_rhi.read_texture(rt_t)
    // Inverting LUT: (30, 60, 200) -> (225, 195, 55).
    let t_inv = px_at(tp, 56, 24, 24)
    if !(close_to(t_inv.0, 225, 12) &&
      close_to(t_inv.1, 195, 12) &&
      close_to(t_inv.2, 55, 12)) {
      dag_ok = false
    }
    rt_t.destroy()

    let errs = dev.validation_errors()
    rt.destroy()
    if grid_ok && dag_ok && errs == 0 {
      println(
        "[2d/blend-modes] OK — 29 blend modes match the W3C reference model, Dilate/Erode/Compose/Table DAG filters pass, 0 validation errors",
      )
    } else {
      println(
        "[2d/blend-modes] FAIL — grid_ok=\{grid_ok} first_bad=\{first_bad} dag_ok=\{dag_ok} errs=\{errs}",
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
        renderer.render_swapchain(sc, @exwin_2d.fit(dl, BM_W, BM_H, sc), clear_color=bg)
      }
      sc.destroy()
    }

    renderer.destroy()
    dev.destroy()
  } catch {
    err => println("[2d/blend-modes] FAIL — \{err}")
  }
}
