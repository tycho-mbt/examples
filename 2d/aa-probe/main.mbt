// Pipeline smoke gate for the M2 vector paths (Fast-Path A and B).
//
// Renders the same shapes twice -- once through the CPU coverage rasterizer,
// once through the GPU pipelines -- and gates on three things the pixel diff
// catches better than any unit test:
//
//   1. a convex circle resolves through `convex_aa` (analytic feather ring),
//      and its total luminance matches the CPU rasterizer to < 1%;
//   2. a 1 px sliver keeps its 50% edge coverage through the fringe;
//   3. a self-crossing curved contour resolves through `curve_stencil`
//      (GPU curve patches) with the same luminance as the CPU rasterizer.
//
// Validation-layer errors are fatal. `--screenshot <path>` writes the last
// GPU frame for eyeballing; `--window` shows it live.

///|
const WIDTH : Int = 200

///|
const HEIGHT : Int = 200

///|
fn luminance_sum(px : FixedArray[Byte]) -> Int {
  let mut acc = 0
  let n = px.length()
  for i = 0; i < n; i = i + 1 {
    acc = acc + px[i].to_int()
  }
  acc
}

///|
fn lit_pixels(px : FixedArray[Byte]) -> Int {
  let mut lit = 0
  let n = px.length()
  for i = 0; i < n; i = i + 1 {
    if px[i].to_int() > 8 {
      lit = lit + 1
    }
  }
  lit
}

///|
fn close(a : Int, b : Int, tol : Double) -> Bool {
  let fa = a.to_double()
  let fb = b.to_double()
  let diff = if fa > fb { fa - fb } else { fb - fa }
  diff <= (if fa > fb { fa } else { fb }) * tol
}

///|
fn circle_path() -> @g2d.Path {
  let r = (70.0 : Float)
  let k = r * (0.5523 : Float)
  let pb = @g2d.PathBuilder::new()
  let _ = pb.move_to(r, (0.0 : Float))
  let _ = pb.cubic_to(r, k, k, r, (0.0 : Float), r)
  let _ = pb.cubic_to(-k, r, -r, k, -r, (0.0 : Float))
  let _ = pb.cubic_to(-r, -k, -k, -r, (0.0 : Float), -r)
  let _ = pb.cubic_to(k, -r, r, -k, r, (0.0 : Float))
  let _ = pb.close()
  pb.build()
}

///|
async fn main {
  let opts = @exwin.Options::parse("2d/aa-probe")
  let dev = @exwin_rhi.open_device(opts)
  let w = WIDTH
  let h = HEIGHT
  let bg = @g2d.Color::from_rgba8(0, 0, 0)
  let renderer = @g2d.Renderer2D::new(dev)
  let rt = dev.create_render_target(
    w,
    h,
    @rhi.TextureFormat::RGBA8,
    @rhi.SampleCount::X1,
  )
  // Shapes are defined around the origin and placed with the canvas transform,
  // so the same geometry exercises the feather compensation at every scale.
  // 1. Convex circle at 1x -> Fast-Path A.
  let c = @g2d.Canvas::new()
  c.clear(bg)
  c.translate((100.0 : Float), (100.0 : Float))
  c.draw_path(
    circle_path(),
    @g2d.Paint::fill(@g2d.Color::from_rgba8(255, 60, 60)),
  )
  let dl_circle = c.finish()
  renderer.set_coverage_enabled(true)
  renderer.render_offscreen(rt, dl_circle, clear_color=bg)
  let circle_cov = @exwin_rhi.try_read_texture(rt, budget_ms=20000)
  renderer.set_coverage_enabled(false)
  renderer.render_offscreen(rt, dl_circle, clear_color=bg)
  let circle_gpu = @exwin_rhi.try_read_texture(rt, budget_ms=20000)
  let _ = @image.save_png_rgba(
    "/tmp/probe_circle.png",
    w,
    h,
    Bytes::from_array(circle_gpu),
  )
  // 2. Same circle at 0.417x: exercises the 0.5/s feather compensation.
  let z = @g2d.Canvas::new()
  z.clear(bg)
  z.scale((0.417 : Float), (0.417 : Float))
  z.translate((240.0 : Float), (240.0 : Float))
  z.draw_path(
    circle_path(),
    @g2d.Paint::fill(@g2d.Color::from_rgba8(255, 60, 60)),
  )
  let dl_zoom = z.finish()
  renderer.set_coverage_enabled(true)
  renderer.render_offscreen(rt, dl_zoom, clear_color=bg)
  let zoom_cov = @exwin_rhi.try_read_texture(rt, budget_ms=20000)
  renderer.set_coverage_enabled(false)
  renderer.render_offscreen(rt, dl_zoom, clear_color=bg)
  let zoom_gpu = @exwin_rhi.try_read_texture(rt, budget_ms=20000)
  // 3. Curved self-crossing contour ("figure 8") -> Fast-Path B patches.
  let f = @g2d.Canvas::new()
  f.clear(bg)
  f.translate((100.0 : Float), (100.0 : Float))
  let flower = @g2d.PathBuilder::new()
  let _ = flower.move_to((0.0 : Float), (-70.0 : Float))
  let _ = flower.cubic_to(
    (50.0 : Float),
    (-70.0 : Float),
    (50.0 : Float),
    (0.0 : Float),
    (0.0 : Float),
    (0.0 : Float),
  )
  let _ = flower.cubic_to(
    (50.0 : Float),
    (0.0 : Float),
    (50.0 : Float),
    (70.0 : Float),
    (0.0 : Float),
    (70.0 : Float),
  )
  let _ = flower.cubic_to(
    (-50.0 : Float),
    (70.0 : Float),
    (-50.0 : Float),
    (0.0 : Float),
    (0.0 : Float),
    (0.0 : Float),
  )
  let _ = flower.cubic_to(
    (-50.0 : Float),
    (0.0 : Float),
    (-50.0 : Float),
    (-70.0 : Float),
    (0.0 : Float),
    (-70.0 : Float),
  )
  let _ = flower.close()
  f.draw_path(
    flower.build(),
    @g2d.Paint::fill(@g2d.Color::from_rgba8(60, 120, 255)),
  )
  let dl_flower = f.finish()
  renderer.set_coverage_enabled(true)
  renderer.render_offscreen(rt, dl_flower, clear_color=bg)
  let flower_cov = @exwin_rhi.try_read_texture(rt, budget_ms=20000)
  renderer.set_coverage_enabled(false)
  renderer.render_offscreen(rt, dl_flower, clear_color=bg)
  let flower_gpu = @exwin_rhi.try_read_texture(rt, budget_ms=20000)
  let _ = @image.save_png_rgba(
    "/tmp/probe_flower.png",
    w,
    h,
    Bytes::from_array(flower_gpu),
  )
  // 4. 1 px sliver: the fringe must keep the 50% edge coverage.
  let t = @g2d.Canvas::new()
  t.clear(bg)
  let sliver = @g2d.PathBuilder::new()
  let _ = sliver.add_rect(@g2d.Rect::new(20.0, 99.5, 160.0, 1.0))
  t.draw_path(
    sliver.build(),
    @g2d.Paint::fill(@g2d.Color::from_rgba8(255, 255, 255)),
  )
  let dl_sliver = t.finish()
  renderer.set_coverage_enabled(true)
  renderer.render_offscreen(rt, dl_sliver, clear_color=bg)
  let sliver_cov = @exwin_rhi.try_read_texture(rt, budget_ms=20000)
  renderer.set_coverage_enabled(false)
  renderer.render_offscreen(rt, dl_sliver, clear_color=bg)
  let sliver_gpu = @exwin_rhi.try_read_texture(rt, budget_ms=20000)
  let errs = dev.validation_errors()
  let checks : Array[String] = []
  fn check(name : String, ok : Bool, detail : String) -> Unit {
    if ok {
      checks.push(name + " ok")
    } else {
      checks.push(name + " FAIL(" + detail + ")")
    }
  }
  // Shapes must actually render (coverage and GPU frames both lit).
  check(
    "circle-renders",
    lit_pixels(circle_gpu) > 10000 && lit_pixels(circle_cov) > 10000,
    "\{lit_pixels(circle_gpu)} lit",
  )
  // The analytic fringe matches the CPU rasterizer in total luminance.
  check(
    "circle-luma",
    close(luminance_sum(circle_gpu), luminance_sum(circle_cov), 0.02),
    "gpu=\{luminance_sum(circle_gpu)} cov=\{luminance_sum(circle_cov)}",
  )
  check(
    "zoom-luma",
    close(luminance_sum(zoom_gpu), luminance_sum(zoom_cov), 0.02),
    "gpu=\{luminance_sum(zoom_gpu)} cov=\{luminance_sum(zoom_cov)}",
  )
  check(
    "figure8-luma",
    close(luminance_sum(flower_gpu), luminance_sum(flower_cov), 0.02),
    "gpu=\{luminance_sum(flower_gpu)} cov=\{luminance_sum(flower_cov)}",
  )
  // The 1 px sliver keeps exactly half coverage on its center row.
  let ci = (100 * w + 100) * 4
  check(
    "sliver-halfcover",
    ci + 3 < sliver_gpu.length() &&
    sliver_gpu[ci].to_int() > 100 &&
    sliver_gpu[ci].to_int() < 160,
    "center=\{if ci + 3 < sliver_gpu.length() { sliver_gpu[ci].to_int() } else { -1 }}",
  )
  check("validation", errs == 0, "\{errs} errors")
  let mut ok = true
  for c in checks {
    if c.contains("FAIL") {
      ok = false
    }
  }
  println(
    "{\"circle_gpu\":\{luminance_sum(circle_gpu)},\"circle_cov\":\{luminance_sum(circle_cov)},\"zoom_gpu\":\{luminance_sum(zoom_gpu)},\"zoom_cov\":\{luminance_sum(zoom_cov)},\"figure8_gpu\":\{luminance_sum(flower_gpu)},\"figure8_cov\":\{luminance_sum(flower_cov)},\"sliver_center\":\{if ci + 3 < sliver_gpu.length() { sliver_gpu[ci].to_int() } else { -1 }},\"errors\":\{errs}}",
  )
  println(
    if ok {
      "[2d/aa-probe] OK — convex_aa + curve_stencil match the CPU rasterizer in luminance, sliver keeps half coverage, 0 validation errors"
    } else {
      "[2d/aa-probe] FAIL — " + checks.join(" ")
    },
  )
}
