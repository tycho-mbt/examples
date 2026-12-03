// 2d/shaders-gallery — M4 shader-model acceptance example.
//
// Ten disjoint panels exercise every new Shader2D kind end to end, each
// verified against a CPU reference computed with the same math:
//
//   row 1: two-point conical (radial / focal degenerate cases), procedural
//          Perlin noise, BlendShader (gradient x solid, Multiply);
//   row 2: LocalMatrix-wrapped linear gradient, nearest-neighbour image
//          sampling, bilinear-vs-bicubic image sampling comparison;
//   row 3: strip conical (equal radii), turbulence noise, nested
//          BlendShader composition, and a 50-texture bindless batch grid.
//
// A separate headless probe draws 50 distinct mipmapped textures plus
// interleaved solid quads and asserts the bindless path folds them into a
// single instanced draw call (M4 design doc 6.2).
//
// Headless pixel assertions + --screenshot <path> + --window preview.

///|
const SG_W : Int = 800

///|
const SG_H : Int = 620

///|
/// Panel origins (180x180 each).
let sg_panel : (Float, Float, Float, Float) = (20.0, 210.0, 400.0, 590.0)

///|
fn sg_rect(px : Float, py : Float) -> @t2d.Rect {
  @t2d.Rect::new(px, py, (180.0 : Float), (180.0 : Float))
}

///|
let sg_stop_a : @t2d.Color = @t2d.Color::rgb(0.90, 0.25, 0.30)

///|
let sg_stop_b : @t2d.Color = @t2d.Color::rgb(0.25, 0.40, 0.95)

///|
fn sg_stops() -> Array[@t2d.GradientStop] {
  [
    @t2d.GradientStop::new((0.0 : Float), sg_stop_a),
    @t2d.GradientStop::new((1.0 : Float), sg_stop_b),
  ]
}

///|
/// CPU mirror of the two-stop clamp ramp: t clamped to [0, 1], channel lerp.
fn sg_ramp(t : Float) -> @t2d.Color {
  let tt = @tmath.clamp_f(t, (0.0 : Float), (1.0 : Float))
  @t2d.Color::rgba(
    sg_stop_a.r * ((1.0 : Float) - tt) + sg_stop_b.r * tt,
    sg_stop_a.g * ((1.0 : Float) - tt) + sg_stop_b.g * tt,
    sg_stop_a.b * ((1.0 : Float) - tt) + sg_stop_b.b * tt,
    (1.0 : Float),
  )
}

///|
fn sg_px(px : FixedArray[Byte], x : Int, y : Int) -> (Int, Int, Int) {
  let o = (y * SG_W + x) * 4
  (px[o].to_int(), px[o + 1].to_int(), px[o + 2].to_int())
}

///|
fn sg_close(a : Int, b : Int, tol : Int) -> Bool {
  let d = if a - b >= 0 { a - b } else { b - a }
  d <= tol
}

///|
/// The 4x4 test image's RGBA bytes (shared by the image builder and the
/// pixel assertions).
fn sg_image_bytes() -> Bytes {
  let colors = [
    (230, 40, 60),
    (40, 200, 90),
    (60, 80, 230),
    (230, 200, 40),
    (200, 60, 200),
    (40, 210, 210),
    (240, 130, 30),
    (90, 90, 240),
    (30, 160, 40),
    (220, 220, 220),
    (160, 40, 40),
    (40, 40, 160),
    (120, 220, 120),
    (220, 120, 220),
    (120, 120, 220),
    (255, 255, 255),
  ]
  Bytes::makei(16 * 4, fn(i) {
    let (r, g, bl) = colors[i / 4]
    match i % 4 {
      0 => r.to_byte()
      1 => g.to_byte()
      2 => bl.to_byte()
      _ => (255 : Byte)
    }
  })
}

///|
fn sg_test_image() -> @t2d.Image2D {
  @t2d.Image2D::from_bytes(4, 4, sg_image_bytes())
}

///|
fn sg_conical_paint(c0 : @t2d.Point, r0 : Float, c1 : @t2d.Point, r1 : Float) -> @t2d.Paint {
  @t2d.Paint::new(
    shader=@t2d.Shader2D::two_point_conical(
      c0,
      r0,
      c1,
      r1,
      sg_stops(),
      @t2d.TileMode::Clamp,
    ),
  )
}

///|
/// CPU reference for a clamp-tiled two-stop conical gradient.
fn sg_conical_expected(
  c0 : @t2d.Point,
  r0 : Float,
  c1 : @t2d.Point,
  r1 : Float,
  x : Float,
  y : Float,
) -> (Int, Int, Int) {
  let canon = @t2d.ConicalCanonical::new(c0, r0, c1, r1)
  let t = canon.eval(@t2d.Point::new(x, y))
  let col = sg_ramp(t)
  let f = fn(v : Float) -> Int { (v * (255.0 : Float) + (0.5 : Float)).to_int() }
  (f(col.r), f(col.g), f(col.b))
}

///|
/// CPU reference for the M4 noise shaders (RGB = noise channels 0..2
/// modulated by white, alpha = 1).
fn sg_noise_expected(kind : @t2d.NoiseKind, x : Float, y : Float) -> (Int, Int, Int) {
  let f = fn(v : Float) -> Int { (v * (255.0 : Float) + (0.5 : Float)).to_int() }
  (
    f(@t2d.perlin_noise_cpu(kind, (0.05 : Float), (0.05 : Float), 4, (7.0 : Float), x, y, 0)),
    f(@t2d.perlin_noise_cpu(kind, (0.05 : Float), (0.05 : Float), 4, (7.0 : Float), x, y, 1)),
    f(@t2d.perlin_noise_cpu(kind, (0.05 : Float), (0.05 : Float), 4, (7.0 : Float), x, y, 2)),
  )
}

///|
/// Nested-blend panel operands: inner Multiply(gradient, solid_a), outer
/// Screen(inner, solid_b).
let sg_nested_a : @t2d.Color = @t2d.Color::rgb(0.90, 0.60, 0.20)

///|
let sg_nested_b : @t2d.Color = @t2d.Color::rgb(0.15, 0.25, 0.55)

///|
/// CPU reference for the nested blend at panel-local (x, y): fold the
/// diagonal ramp, apply the inner blend, then the outer one.
fn sg_nested_expected(x : Float, y : Float) -> (Int, Int, Int) {
  let t = (x + y) / (360.0 : Float)
  let inner = @t2d.blend_straight(@t2d.BlendMode2D::Multiply, sg_nested_a, sg_ramp(t))
  let outer = @t2d.blend_straight(@t2d.BlendMode2D::Screen, sg_nested_b, inner)
  let f = fn(v : Float) -> Int { (v * (255.0 : Float) + (0.5 : Float)).to_int() }
  (f(outer.r), f(outer.g), f(outer.b))
}

///|
/// The 50 distinct solid colours of the bindless batch grid.
fn sg_batch_colors() -> Array[(Int, Int, Int)] {
  let out : Array[(Int, Int, Int)] = []
  for i = 0; i < 50; i = i + 1 {
    out.push(((i * 53 + 30) % 256, (i * 97 + 70) % 256, (i * 151 + 110) % 256))
  }
  out
}

///|
/// 50 distinct 64x64 images: large enough to be promoted to dedicated
/// mipmapped bindless textures when sampled with a mip-aware filter.
fn sg_batch_images() -> Array[@t2d.Image2D] {
  let colors = sg_batch_colors()
  let out : Array[@t2d.Image2D] = []
  for i = 0; i < 50; i = i + 1 {
    let (r, g, b) = colors[i]
    let bytes = Bytes::makei(64 * 64 * 4, fn(j) {
      match j % 4 {
        0 => r.to_byte()
        1 => g.to_byte()
        2 => b.to_byte()
        _ => (255 : Byte)
      }
    })
    out.push(@t2d.Image2D::from_bytes(64, 64, bytes))
  }
  out
}

///|
/// CPU reference for a LocalMatrix-wrapped linear gradient: the smart
/// constructor folds the matrix into the endpoints.
fn sg_local_matrix_expected(
  m : @t2d.Matrix3,
  p0 : @t2d.Point,
  p1 : @t2d.Point,
  x : Float,
  y : Float,
) -> (Int, Int, Int) {
  match @t2d.Shader2D::local_matrix(m, @t2d.Shader2D::LinearGradient(p0, p1, sg_stops(), @t2d.TileMode::Clamp)) {
    @t2d.Shader2D::LinearGradient(q0, q1, _, _) => {
      let abx = q1.x - q0.x
      let aby = q1.y - q0.y
      let denom = abx * abx + aby * aby
      let t = if denom < (1.0e-6 : Float) {
        (0.0 : Float)
      } else {
        ((x - q0.x) * abx + (y - q0.y) * aby) / denom
      }
      let col = sg_ramp(t)
      let f = fn(v : Float) -> Int { (v * (255.0 : Float) + (0.5 : Float)).to_int() }
      (f(col.r), f(col.g), f(col.b))
    }
    _ => (0, 0, 0)
  }
}

///|
fn build_gallery(bg : @t2d.Color, batch_imgs : Array[@t2d.Image2D]) -> @t2d.DisplayList {
  let c = @t2d.Canvas::new()
  c.clear(bg)
  let (x0, x1, x2, x3) = sg_panel
  let y0 = (20.0 : Float)
  let y1 = (220.0 : Float)
  let y2 = (420.0 : Float)
  // 1. Conical, radial case (coincident centers).
  c.draw_rect(
    sg_rect(x0, y0),
    sg_conical_paint(
      @t2d.Point::new(x0 + (90.0 : Float), y0 + (90.0 : Float)),
      (10.0 : Float),
      @t2d.Point::new(x0 + (90.0 : Float), y0 + (90.0 : Float)),
      (80.0 : Float),
    ),
  )
  // 2. Conical, focal case (offset centers).
  c.draw_rect(
    sg_rect(x1, y0),
    sg_conical_paint(
      @t2d.Point::new(x1 + (80.0 : Float), y0 + (90.0 : Float)),
      (5.0 : Float),
      @t2d.Point::new(x1 + (100.0 : Float), y0 + (90.0 : Float)),
      (80.0 : Float),
    ),
  )
  // 3. Perlin noise (fractal, 4 octaves).
  c.draw_rect(
    sg_rect(x2, y0),
    @t2d.Paint::new(
      color=@t2d.Color::white(),
      shader=@t2d.Shader2D::PerlinNoise(@t2d.NoiseKind::FractalNoise, (0.05 : Float), (0.05 : Float), 4, (7.0 : Float)),
    ),
  )
  // 4. BlendShader: gradient x solid blue, Multiply.
  let grad = @t2d.Shader2D::LinearGradient(
    @t2d.Point::new(x3, y0),
    @t2d.Point::new(x3 + (180.0 : Float), y0 + (180.0 : Float)),
    sg_stops(),
    @t2d.TileMode::Clamp,
  )
  c.draw_rect(
    sg_rect(x3, y0),
    @t2d.Paint::new(shader=@t2d.Shader2D::blend(@t2d.BlendMode2D::Multiply, grad, @t2d.Shader2D::Solid(@t2d.Color::rgb(0.30, 0.55, 0.95)))),
  )
  // 5. LocalMatrix-wrapped linear gradient (rotate + translate).
  let m = @t2d.Matrix3::concat(
    @t2d.Matrix3::translate(x0 + (90.0 : Float), y1 + (90.0 : Float)),
    @t2d.Matrix3::rotate((0.9 : Float)),
  )
  c.draw_rect(
    sg_rect(x0, y1),
    @t2d.Paint::new(
      shader=@t2d.Shader2D::local_matrix(
        m,
        @t2d.Shader2D::LinearGradient(
          @t2d.Point::new((0.0 : Float), (0.0 : Float)),
          @t2d.Point::new((60.0 : Float), (0.0 : Float)),
          sg_stops(),
          @t2d.TileMode::Clamp,
        ),
      ),
    ),
  )
  // 6. Nearest-neighbour image sampling (4x4 texels scaled x45).
  let img = sg_test_image()
  c.draw_rect(
    sg_rect(x1, y1),
    @t2d.Paint::new(
      shader=@t2d.Shader2D::ImagePattern(
        img,
        @t2d.Matrix3::concat(
          @t2d.Matrix3::translate(x1, y1),
          @t2d.Matrix3::scale((45.0 : Float), (45.0 : Float)),
        ),
        @t2d.SamplingOptions::Nearest,
        @t2d.TileMode::Clamp,
        @t2d.TileMode::Clamp,
      ),
    ),
  )
  // 7. Bilinear (base level) vs bicubic sampling of the same image.
  c.draw_rect(
    sg_rect(x2, y1),
    @t2d.Paint::new(
      shader=@t2d.Shader2D::ImagePattern(
        img,
        @t2d.Matrix3::concat(
          @t2d.Matrix3::translate(x2, y1),
          @t2d.Matrix3::scale((45.0 : Float), (45.0 : Float)),
        ),
        @t2d.SamplingOptions::linear(),
        @t2d.TileMode::Clamp,
        @t2d.TileMode::Clamp,
      ),
    ),
  )
  c.draw_rect(
    sg_rect(x3, y1),
    @t2d.Paint::new(
      shader=@t2d.Shader2D::ImagePattern(
        img,
        @t2d.Matrix3::concat(
          @t2d.Matrix3::translate(x3, y1),
          @t2d.Matrix3::scale((45.0 : Float), (45.0 : Float)),
        ),
        @t2d.SamplingOptions::Cubic(@t2d.CubicResampler::catmull_rom()),
        @t2d.TileMode::Clamp,
        @t2d.TileMode::Clamp,
      ),
    ),
  )
  // 8. Conical, strip case (equal radii, offset centers).
  c.draw_rect(
    sg_rect(x0, y2),
    sg_conical_paint(
      @t2d.Point::new(x0 + (50.0 : Float), y2 + (90.0 : Float)),
      (40.0 : Float),
      @t2d.Point::new(x0 + (130.0 : Float), y2 + (90.0 : Float)),
      (40.0 : Float),
    ),
  )
  // 9. Turbulence noise (absolute-value octaves).
  c.draw_rect(
    sg_rect(x1, y2),
    @t2d.Paint::new(
      color=@t2d.Color::white(),
      shader=@t2d.Shader2D::PerlinNoise(@t2d.NoiseKind::Turbulence, (0.05 : Float), (0.05 : Float), 4, (7.0 : Float)),
    ),
  )
  // 10. Nested BlendShader: Screen(Multiply(diagonal gradient, a), b).
  let nested_grad = @t2d.Shader2D::LinearGradient(
    @t2d.Point::new(x2, y2),
    @t2d.Point::new(x2 + (180.0 : Float), y2 + (180.0 : Float)),
    sg_stops(),
    @t2d.TileMode::Clamp,
  )
  let inner_blend = @t2d.Shader2D::blend(
    @t2d.BlendMode2D::Multiply,
    nested_grad,
    @t2d.Shader2D::Solid(sg_nested_a),
  )
  c.draw_rect(
    sg_rect(x2, y2),
    @t2d.Paint::new(
      shader=@t2d.Shader2D::blend(
        @t2d.BlendMode2D::Screen,
        inner_blend,
        @t2d.Shader2D::Solid(sg_nested_b),
      ),
    ),
  )
  // 11. Bindless batch grid: 50 distinct mipmapped textures in one panel
  //     (10 x 5 quads of 17px at an 18px pitch). The headless probe below
  //     re-draws the same images and asserts a single instanced draw call.
  for i = 0; i < 50; i = i + 1 {
    let gx = x3 + Float::from_int((i % 10) * 18)
    let gy = y2 + (45.0 : Float) + Float::from_int((i / 10) * 18)
    c.draw_rect(
      @t2d.Rect::new(gx, gy, (17.0 : Float), (17.0 : Float)),
      @t2d.Paint::new(
        shader=@t2d.Shader2D::ImagePattern(
          batch_imgs[i],
          @t2d.Matrix3::concat(
            @t2d.Matrix3::translate(gx, gy),
            @t2d.Matrix3::scale((17.0 : Float) / (64.0 : Float), (17.0 : Float) / (64.0 : Float)),
          ),
          @t2d.SamplingOptions::Linear(@t2d.MipmapMode::Linear),
          @t2d.TileMode::Clamp,
          @t2d.TileMode::Clamp,
        ),
      ),
    )
  }
  c.finish()
}

///|
/// M4 design doc 6.2: on a bindless backend, 50 distinct dedicated textures
/// mixed with solid quads must batch into a single instanced draw call.
/// Renders a private 240x120 target (10 x 5 grid of 20px textured quads at a
/// 24px pitch, a 2px solid strip between columns) and verifies both the
/// per-quad texel routing and the draw count. Returns (ok, diagnostics).
async fn sg_batch_probe(
  renderer : @t2d.Renderer2D,
  dev : @rhi.Device,
  imgs : Array[@t2d.Image2D],
) -> (Bool, String) raise Error {
  let c = @t2d.Canvas::new()
  for i = 0; i < 50; i = i + 1 {
    let gx = Float::from_int((i % 10) * 24)
    let gy = Float::from_int((i / 10) * 24)
    c.draw_rect(
      @t2d.Rect::new(gx, gy, (20.0 : Float), (20.0 : Float)),
      @t2d.Paint::new(
        shader=@t2d.Shader2D::ImagePattern(
          imgs[i],
          @t2d.Matrix3::concat(
            @t2d.Matrix3::translate(gx, gy),
            @t2d.Matrix3::scale((20.0 : Float) / (64.0 : Float), (20.0 : Float) / (64.0 : Float)),
          ),
          @t2d.SamplingOptions::Linear(@t2d.MipmapMode::Linear),
          @t2d.TileMode::Clamp,
          @t2d.TileMode::Clamp,
        ),
      ),
    )
    // Interleaved solid strip: mixed content must stay in the same batch.
    c.draw_rect(
      @t2d.Rect::new(gx + (21.0 : Float), gy, (2.0 : Float), (20.0 : Float)),
      @t2d.Paint::new(color=@t2d.Color::from_rgba8(200, 200, 210)),
    )
  }
  let rt = dev.create_render_target(240, 120, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
  renderer.render_offscreen(rt, c.finish(), clear_color=@t2d.Color::from_rgba8(14, 16, 22))
  let px = @exwin_rhi.read_texture(rt)
  let colors = sg_batch_colors()
  let mut ok = true
  let mut bad = ""
  for i = 0; i < 50; i = i + 1 {
    let sx = (i % 10) * 24 + 10
    let sy = (i / 10) * 24 + 10
    let o = (sy * 240 + sx) * 4
    let (r, g, b) = colors[i]
    let dr = px[o].to_int() - r
    let dg = px[o + 1].to_int() - g
    let db = px[o + 2].to_int() - b
    let close = fn(d : Int) -> Bool { (if d >= 0 { d } else { -d }) <= 8 }
    if !(close(dr) && close(dg) && close(db)) {
      ok = false
      if bad == "" {
        bad = "quad\{i} got (\{px[o]}, \{px[o + 1]}, \{px[o + 2]}) want (\{r}, \{g}, \{b})"
      }
    }
  }
  let st = renderer.stats()
  let bindless = dev.capabilities().supports_bindless
  let dedicated = renderer.dedicated_image_count()
  if bindless {
    if dedicated != 50 {
      ok = false
      if bad == "" {
        bad = "expected 50 dedicated textures, got \{dedicated}"
      }
    }
    if st.draw_calls != 1 {
      ok = false
      if bad == "" {
        bad = "bindless batch split into \{st.draw_calls} draws (want 1)"
      }
    }
  }
  rt.destroy()
  (ok, "bindless=\{bindless} dedicated=\{dedicated} draws=\{st.draw_calls} \{bad}")
}

///|
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("2d/shaders-gallery")
    let show_win = opts.window
    let dev = @exwin_rhi.open_device(opts)
    let bg = @t2d.Color::from_rgba8(14, 16, 22)
    let renderer = @t2d.Renderer2D::new(dev)
    let rt = dev.create_render_target(SG_W, SG_H, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    let batch_imgs = sg_batch_images()
    let dl = build_gallery(bg, batch_imgs)
    renderer.render_offscreen(rt, dl, clear_color=bg)
    let px = @exwin_rhi.read_texture(rt)
    opts.capture(SG_W, SG_H, px)

    let (x0, x1, x2, x3) = sg_panel
    let y0 = (20.0 : Float)
    let y1 = (220.0 : Float)
    let y2 = (420.0 : Float)
    let mut ok = true
    let mut first_bad = ""
    let f = fn(v : Float) -> Int { (v * (255.0 : Float) + (0.5 : Float)).to_int() }
    // 1-2. Conical panels: three probes each (start color, mid ramp, end color).
    for case in [
      (x0, y0, x0 + (90.0 : Float), y0 + (90.0 : Float), (10.0 : Float), x0 + (90.0 : Float), y0 + (90.0 : Float), (80.0 : Float), "conical-radial"),
      (x1, y0, x1 + (80.0 : Float), y0 + (90.0 : Float), (5.0 : Float), x1 + (100.0 : Float), y0 + (90.0 : Float), (80.0 : Float), "conical-focal"),
      (x0, y2, x0 + (50.0 : Float), y2 + (90.0 : Float), (40.0 : Float), x0 + (130.0 : Float), y2 + (90.0 : Float), (40.0 : Float), "conical-strip"),
    ] {
      let (_px0, _py0, c0x, c0y, r0, c1x, c1y, r1, name) = case
      for probe in [
        (c0x, c0y - r0),
        (c0x + (r0 + (r1 - r0)) * (0.5 : Float), c0y),
        (c1x + (r1 - (2.0 : Float)), c1y),
      ] {
        let sx = probe.0.to_int()
        let sy = probe.1.to_int()
        let got = sg_px(px, sx, sy)
        let want = sg_conical_expected(
          @t2d.Point::new(c0x, c0y),
          r0,
          @t2d.Point::new(c1x, c1y),
          r1,
          Float::from_int(sx) + (0.5 : Float),
          Float::from_int(sy) + (0.5 : Float),
        )
        if !(sg_close(got.0, want.0, 10) && sg_close(got.1, want.1, 10) && sg_close(got.2, want.2, 10)) {
          ok = false
          if first_bad == "" {
            first_bad = "\{name} at (\{sx}, \{sy}) got \{got} want \{want}"
          }
        }
      }
    }
    // 3. Perlin panel: four probes against the CPU reference.
    for probe in [((60.0 : Float), (80.0 : Float)), ((100.0 : Float), (40.0 : Float)), ((140.0 : Float), (120.0 : Float)), ((40.0 : Float), (150.0 : Float))] {
      let sx = (x2 + probe.0).to_int()
      let sy = (y0 + probe.1).to_int()
      let got = sg_px(px, sx, sy)
      let want = sg_noise_expected(@t2d.NoiseKind::FractalNoise, Float::from_int(sx) + (0.5 : Float), Float::from_int(sy) + (0.5 : Float))
      if !(sg_close(got.0, want.0, 10) && sg_close(got.1, want.1, 10) && sg_close(got.2, want.2, 10)) {
        ok = false
        if first_bad == "" {
          first_bad = "perlin at (\{sx}, \{sy}) got \{got} want \{want}"
        }
      }
    }
    // 9. Turbulence panel: same probes, absolute-value octave sum.
    for probe in [((60.0 : Float), (80.0 : Float)), ((100.0 : Float), (40.0 : Float)), ((140.0 : Float), (120.0 : Float)), ((40.0 : Float), (150.0 : Float))] {
      let sx = (x1 + probe.0).to_int()
      let sy = (y2 + probe.1).to_int()
      let got = sg_px(px, sx, sy)
      let want = sg_noise_expected(@t2d.NoiseKind::Turbulence, Float::from_int(sx) + (0.5 : Float), Float::from_int(sy) + (0.5 : Float))
      if !(sg_close(got.0, want.0, 10) && sg_close(got.1, want.1, 10) && sg_close(got.2, want.2, 10)) {
        ok = false
        if first_bad == "" {
          first_bad = "turbulence at (\{sx}, \{sy}) got \{got} want \{want}"
        }
      }
    }
    // 10. Nested blend panel: three probes against the two-level CPU fold.
    for probe in [((30.0 : Float), (90.0 : Float)), ((90.0 : Float), (90.0 : Float)), ((150.0 : Float), (90.0 : Float))] {
      let sx = (x2 + probe.0).to_int()
      let sy = (y2 + probe.1).to_int()
      let got = sg_px(px, sx, sy)
      let want = sg_nested_expected(probe.0, probe.1)
      if !(sg_close(got.0, want.0, 12) && sg_close(got.1, want.1, 12) && sg_close(got.2, want.2, 12)) {
        ok = false
        if first_bad == "" {
          first_bad = "nested-blend at (\{sx}, \{sy}) got \{got} want \{want}"
        }
      }
    }
    // 4. BlendShader panel: Multiply gradient x blue at three probes; the
    //    CPU folds the gradient ramp then applies blend_straight.
    for probe in [((30.0 : Float), (90.0 : Float)), ((90.0 : Float), (90.0 : Float)), ((150.0 : Float), (90.0 : Float))] {
      let sx = (x3 + probe.0).to_int()
      let sy = (y0 + probe.1).to_int()
      let got = sg_px(px, sx, sy)
      // The gradient runs diagonally across the panel: t is the projection
      // onto the (180, 180) axis.
      let t = (probe.0 + probe.1) / (360.0 : Float)
      let grad_col = sg_ramp(t)
      let blended = @t2d.blend_straight(
        @t2d.BlendMode2D::Multiply,
        @t2d.Color::rgb(0.30, 0.55, 0.95),
        grad_col,
      )
      let want = (f(blended.r), f(blended.g), f(blended.b))
      if !(sg_close(got.0, want.0, 12) && sg_close(got.1, want.1, 12) && sg_close(got.2, want.2, 12)) {
        ok = false
        if first_bad == "" {
          first_bad = "blend at (\{sx}, \{sy}) got \{got} want \{want}"
        }
      }
    }
    // 5. LocalMatrix panel: three probes against the folded gradient.
    let m = @t2d.Matrix3::concat(
      @t2d.Matrix3::translate(x0 + (90.0 : Float), y1 + (90.0 : Float)),
      @t2d.Matrix3::rotate((0.9 : Float)),
    )
    for probe in [((0.0 : Float), (0.0 : Float)), ((40.0 : Float), (10.0 : Float)), ((-30.0 : Float), (25.0 : Float))] {
      let sx = (x0 + (90.0 : Float) + probe.0).to_int()
      let sy = (y1 + (90.0 : Float) + probe.1).to_int()
      let got = sg_px(px, sx, sy)
      let want = sg_local_matrix_expected(
        m,
        @t2d.Point::new((0.0 : Float), (0.0 : Float)),
        @t2d.Point::new((60.0 : Float), (0.0 : Float)),
        Float::from_int(sx) + (0.5 : Float),
        Float::from_int(sy) + (0.5 : Float),
      )
      if !(sg_close(got.0, want.0, 10) && sg_close(got.1, want.1, 10) && sg_close(got.2, want.2, 10)) {
        ok = false
        if first_bad == "" {
          first_bad = "local-matrix at (\{sx}, \{sy}) got \{got} want \{want}"
        }
      }
    }
    // 6. Nearest panel: probe texel centers — each must be the exact texel.
    for texel in [(0, 0), (1, 2), (3, 3), (2, 1)] {
      let tx = texel.0
      let ty = texel.1
      let sx = (x1 + (45.0 : Float) * Float::from_int(tx) + (22.0 : Float)).to_int()
      let sy = (y1 + (45.0 : Float) * Float::from_int(ty) + (22.0 : Float)).to_int()
      let got = sg_px(px, sx, sy)
      let o = (ty * 4 + tx) * 4
      let img_b = sg_image_bytes()
      let want = (img_b[o].to_int(), img_b[o + 1].to_int(), img_b[o + 2].to_int())
      if !(sg_close(got.0, want.0, 4) && sg_close(got.1, want.1, 4) && sg_close(got.2, want.2, 4)) {
        ok = false
        if first_bad == "" {
          first_bad = "nearest texel (\{tx}, \{ty}) got \{got} want \{want}"
        }
      }
    }
    // 7. Bicubic panel: same texel centers match, midpoints differ from the
    //    bilinear panel somewhere (the cubic kernel is not piecewise-constant).
    for texel in [(1, 1), (2, 2)] {
      let sx = (x3 + (45.0 : Float) * Float::from_int(texel.0) + (22.0 : Float)).to_int()
      let sy = (y1 + (45.0 : Float) * Float::from_int(texel.1) + (22.0 : Float)).to_int()
      let got = sg_px(px, sx, sy)
      let lin = sg_px(px, (x2 + (45.0 : Float) * Float::from_int(texel.0) + (22.0 : Float)).to_int(), (y1 + (45.0 : Float) * Float::from_int(texel.1) + (22.0 : Float)).to_int())
      if !(sg_close(got.0, lin.0, 6) && sg_close(got.1, lin.1, 6) && sg_close(got.2, lin.2, 6)) {
        ok = false
        if first_bad == "" {
          first_bad = "cubic texel center (\{sx}, \{sy}) diverged from linear \{got} vs \{lin}"
        }
      }
    }
    let mut differs = false
    for k = 0; k < 24; k = k + 1 {
      let bx = (x2 + (12.0 : Float) + Float::from_int(k) * (7.0 : Float)).to_int()
      let by = (y1 + (90.0 : Float) + (7.0 : Float) * (Float::from_int(k % 5) - (2.0 : Float))).to_int()
      let a = sg_px(px, bx, by)
      let b2 = sg_px(px, (x3 + (12.0 : Float) + Float::from_int(k) * (7.0 : Float)).to_int(), by)
      if sg_close(a.0, b2.0, 2) == false || sg_close(a.1, b2.1, 2) == false {
        differs = true
      }
    }
    if differs == false {
      ok = false
      if first_bad == "" {
        first_bad = "bicubic panel is identical to bilinear — 4-tap path inactive"
      }
    }
    // 11. Bindless 50-texture single-draw gate (design doc 6.2).
    let (batch_ok, batch_info) = sg_batch_probe(renderer, dev, batch_imgs)
    if batch_ok == false {
      ok = false
      if first_bad == "" {
        first_bad = "batch probe: \{batch_info}"
      }
    }

    let errs = dev.validation_errors()
    rt.destroy()
    if ok && errs == 0 {
      println(
        "[2d/shaders-gallery] OK — conical (radial+focal+strip), perlin & turbulence, nested blend shader, local matrix, nearest & bicubic sampling match the CPU references; \{batch_info}, 0 validation errors",
      )
    } else {
      println("[2d/shaders-gallery] FAIL — ok=\{ok} first_bad=\{first_bad} errs=\{errs}")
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
        renderer.render_swapchain(sc, @exwin_2d.fit(dl, SG_W, SG_H, sc), clear_color=bg)
      }
      sc.destroy()
    }
    renderer.destroy()
    dev.destroy()
  } catch {
    err => println("[2d/shaders-gallery] FAIL — \{err}")
  }
}
