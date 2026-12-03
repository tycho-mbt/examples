// 2d/runtime-effect — M4 AOT runtime-effect acceptance example.
//
// Renders three wave-ripple blobs driven by the AOT `RuntimeShaderBundle`
// produced by tools/gen-runtime-effect.py from wave.frag: one graphics
// pipeline per (effect, blend, format, clip) key built lazily from the
// bundle's 4-language fragments, uniforms streamed through the per-frame UBO
// ring. The expected pixels are computed on the CPU with the same math the
// shader performs, turning the blobs into golden tests. The three rects are
// laid out disjoint so every probe reads exactly one effect quad.
//
// Headless pixel assertions + --screenshot <path> + --window preview.

///|
const RE_W : Int = 420

///|
const RE_H : Int = 340

///|
/// Blob geometry: (x, y, size, time, amplitude, frequency).
let re_blob_geo : Array[(Float, Float, Float, Float, Float, Float)] = [
  ((20.0 : Float), (20.0 : Float), (150.0 : Float), (0.25 : Float), (0.85 : Float), (0.11 : Float)),
  ((270.0 : Float), (20.0 : Float), (130.0 : Float), (0.60 : Float), (0.55 : Float), (0.16 : Float)),
  ((110.0 : Float), (175.0 : Float), (160.0 : Float), (0.90 : Float), (0.70 : Float), (0.20 : Float)),
]

///|
let re_blob_colors : Array[(@t2d.Color, @t2d.Color)] = [
  (@t2d.Color::rgb(0.95, 0.45, 0.25), @t2d.Color::rgb(0.20, 0.35, 0.95)),
  (@t2d.Color::rgb(0.30, 0.90, 0.55), @t2d.Color::rgb(0.90, 0.20, 0.60)),
  (@t2d.Color::rgb(0.98, 0.85, 0.30), @t2d.Color::rgb(0.35, 0.15, 0.70)),
]

///|
/// Pack one instance's 48-byte std140 uniform block:
///   vec4 color_a (rgb + unused), vec4 color_b (rgb + freq),
///   vec4 misc (time, amplitude, center_x, center_y) — the center is in the
///   effect's local coordinate space (the canvas space for top-level draws).
fn re_uniforms(
  ca : @t2d.Color,
  cb : @t2d.Color,
  freq : Float,
  time : Float,
  amplitude : Float,
  cx : Float,
  cy : Float,
) -> FixedArray[Float] {
  [
    ca.r, ca.g, ca.b, (0.0 : Float),
    cb.r, cb.g, cb.b, freq,
    time, amplitude, cx, cy,
  ]
}

///|
fn build_runtime_scene(bg : @t2d.Color) -> @t2d.DisplayList {
  let c = @t2d.Canvas::new()
  c.clear(bg)
  let effect = @t2d.RuntimeEffect2D::register(wave_bundle)
  for i = 0; i < re_blob_geo.length(); i = i + 1 {
    let (x, y, size, time, amp, freq) = re_blob_geo[i]
    let (ca, cb) = re_blob_colors[i]
    let paint = @t2d.Paint::new(
      shader=effect.make_shader(
        re_uniforms(
          ca,
          cb,
          freq,
          time,
          amp,
          x + size * (0.5 : Float),
          y + size * (0.5 : Float),
        ),
      ),
    )
    c.draw_rect(@t2d.Rect::new(x, y, size, size), paint)
  }
  c.finish()
}

///|
fn re_px_at(px : FixedArray[Byte], w : Int, x : Int, y : Int) -> (Int, Int, Int, Int) {
  let o = (y * w + x) * 4
  (
    px[o].to_int(),
    px[o + 1].to_int(),
    px[o + 2].to_int(),
    px[o + 3].to_int(),
  )
}

///|
fn re_close(a : Int, b : Int, tol : Int) -> Bool {
  let d = if a - b >= 0 { a - b } else { b - a }
  d <= tol
}

///|
fn re_smoothstep(e0 : Float, e1 : Float, x : Float) -> Float {
  let t = @tmath.clamp_f((x - e0) / (e1 - e0), (0.0 : Float), (1.0 : Float))
  t * t * ((3.0 : Float) - (2.0 : Float) * t)
}

///|
/// CPU mirror of wave.frag: premultiplied RGBA8 the shader must produce at
/// absolute local point (px, py) for a blob centered at (cx, cy).
fn re_expected(
  ca : @t2d.Color,
  cb : @t2d.Color,
  freq : Float,
  time : Float,
  amp : Float,
  cx : Float,
  cy : Float,
  px : Float,
  py : Float,
) -> (Int, Int, Int, Int) {
  let dx = px - cx
  let dy = py - cy
  let r = @tmath.sqrt(dx * dx + dy * dy)
  let wave = @tmath.sin(r * freq - time * (6.2831853 : Float)) * (0.5 : Float) + (0.5 : Float)
  let ring = re_smoothstep((0.35 : Float), (0.65 : Float), wave) * amp + ((1.0 : Float) - re_smoothstep((0.30 : Float), (0.70 : Float), wave)) * ((1.0 : Float) - amp)
  let rgb_r = ca.r * ((1.0 : Float) - ring) + cb.r * ring
  let rgb_g = ca.g * ((1.0 : Float) - ring) + cb.g * ring
  let rgb_b = ca.b * ((1.0 : Float) - ring) + cb.b * ring
  let a = (1.0 : Float) - re_smoothstep((70.0 : Float), (150.0 : Float), r)
  let f = fn(v : Float) -> Int { (v * a * (255.0 : Float) + (0.5 : Float)).to_int() }
  (f(rgb_r), f(rgb_g), f(rgb_b), (a * (255.0 : Float) + (0.5 : Float)).to_int())
}

///|
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("2d/runtime-effect")
    let show_win = opts.window
    let dev = @exwin_rhi.open_device(opts)
    let bg = @t2d.Color::from_rgba8(10, 12, 18)
    let renderer = @t2d.Renderer2D::new(dev)
    // Register the AOT bundle (validated at registration time).
    let _effect = @t2d.RuntimeEffect2D::register(wave_bundle)

    let rt = dev.create_render_target(RE_W, RE_H, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    let dl = build_runtime_scene(bg)
    renderer.render_offscreen(rt, dl, clear_color=bg)
    let px = @exwin_rhi.read_texture(rt)
    opts.capture(RE_W, RE_H, px)

    let mut ok = true
    let mut first_bad = ""
    // 1. Background stays untouched at two corners.
    for corner in [(4, 4), (RE_W - 5, RE_H - 5)] {
      let (r, g, b, a) = re_px_at(px, RE_W, corner.0, corner.1)
      if !(re_close(r, 10, 2) && re_close(g, 12, 2) && re_close(b, 18, 2) && a == 255) {
        ok = false
        first_bad = "background \{corner}"
      }
    }
    // 2. Inside each disjoint blob the shader must match the CPU reference
    //    at three sample points (center + two offsets).
    for i = 0; i < re_blob_geo.length(); i = i + 1 {
      let (x, y, size, time, amp, freq) = re_blob_geo[i]
      let (ca, cb) = re_blob_colors[i]
      let cx = x + size * (0.5 : Float)
      let cy = y + size * (0.5 : Float)
      for probe in [
        ((0.0 : Float), (0.0 : Float)),
        (size * (0.25 : Float), (0.0 : Float)),
        ((0.0 : Float), size * (0.3 : Float)),
      ] {
        let sx = (cx + probe.0 - (0.5 : Float)).to_int()
        let sy = (cy + probe.1 - (0.5 : Float)).to_int()
        let (r, g, bp, a) = re_px_at(px, RE_W, sx, sy)
        let (er, eg, eb, ea) = re_expected(
          ca,
          cb,
          freq,
          time,
          amp,
          cx,
          cy,
          cx + probe.0,
          cy + probe.1,
        )
        if !(re_close(r, er, 10) && re_close(g, eg, 10) && re_close(bp, eb, 10) && re_close(a, ea, 6)) {
          ok = false
          if first_bad == "" {
            first_bad = "blob\{i} at (\{sx}, \{sy}) got (\{r}, \{g}, \{bp}, \{a}) want (\{er}, \{eg}, \{eb}, \{ea})"
          }
        }
      }
    }

    let errs = dev.validation_errors()
    rt.destroy()
    if ok && errs == 0 {
      println(
        "[2d/runtime-effect] OK — AOT bundle draws 3 disjoint wave effects matching the CPU reference, 0 validation errors",
      )
    } else {
      println(
        "[2d/runtime-effect] FAIL — ok=\{ok} first_bad=\{first_bad} errs=\{errs}",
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
        renderer.render_swapchain(sc, @exwin_2d.fit(dl, RE_W, RE_H, sc), clear_color=bg)
      }
      sc.destroy()
    }
    renderer.destroy()
    dev.destroy()
  } catch {
    err => println("[2d/runtime-effect] FAIL — \{err}")
  }
}
