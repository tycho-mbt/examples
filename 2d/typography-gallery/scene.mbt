// M5 — typography gallery: gamma-corrected text on dark/light themes, 4x
// subpixel small text, gradient and stroke foreground paint, rich decoration
// lines (wavy / dashed / dotted / double) and TextBlob zero-reshape replay.
// --window for live preview, --screenshot <path> for PNG.

///|
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("2d/typography-gallery")
    let show_win = opts.window
    let latin_bytes = @fonts.latin()
    if latin_bytes.length() == 0 {
      println("[2d/typography-gallery] SKIP — DejaVu Sans not installed")
      return
    }
    let font = match @t2d.FontFace::from_bytes(latin_bytes) {
      Some(f) => f
      None => {
        println("[2d/typography-gallery] SKIP — font parse failed")
        return
      }
    }
    let dev = @exwin_rhi.open_device(opts)
    let w = 800
    let h = 600
    let c = @t2d.Canvas::new()
    c.clear(@t2d.Color::from_rgba8(16, 18, 28))

    // Light panel (gamma: dark ink on light background keeps stem weight).
    c.draw_rect(
      @t2d.Rect::new((420.0 : Float), (20.0 : Float), (360.0 : Float), (180.0 : Float)),
      @t2d.Paint::fill(@t2d.Color::from_rgba8(245, 245, 248)),
    )
    let light = @t2d.ParagraphBuilder::new()
      .add_text(
        "Light theme 0123",
        style=@t2d.TextStyle::new(
          font=font,
          font_size=(22.0 : Float),
          color=@t2d.Color::from_rgba8(20, 20, 25),
        ),
      )
      .build()
    light.layout((340.0 : Float))
    c.draw_paragraph(light, @t2d.Point::new((436.0 : Float), (60.0 : Float)))

    // Dark theme small text (4x subpixel positioning).
    let small = @t2d.ParagraphBuilder::new()
      .add_text(
        "Subpixel 10px 0123456789 fi ffi",
        style=@t2d.TextStyle::new(
          font=font,
          font_size=(11.0 : Float),
          color=@t2d.Color::from_rgba8(220, 228, 240),
        ),
      )
      .build()
    small.layout((380.0 : Float))
    c.draw_paragraph(small, @t2d.Point::new((24.0 : Float), (40.0 : Float)))

    // Gradient foreground text.
    let grad = @t2d.Paint::new(shader=@t2d.Shader2D::LinearGradient(
      @t2d.Point::new((0.0 : Float), (0.0 : Float)),
      @t2d.Point::new((300.0 : Float), (0.0 : Float)),
      [
        @t2d.GradientStop::new((0.0 : Float), @t2d.Color::from_rgba8(255, 90, 120)),
        @t2d.GradientStop::new((0.5 : Float), @t2d.Color::from_rgba8(255, 200, 80)),
        @t2d.GradientStop::new((1.0 : Float), @t2d.Color::from_rgba8(90, 200, 255)),
      ],
      @t2d.TileMode::Clamp,
    ))
    let gradient_text = @t2d.ParagraphBuilder::new()
      .add_text(
        "Gradient",
        style=@t2d.TextStyle::new(
          font=font,
          font_size=(48.0 : Float),
          foreground_paint=grad,
        ),
      )
      .build()
    gradient_text.layout((380.0 : Float))
    c.draw_paragraph(gradient_text, @t2d.Point::new((24.0 : Float), (110.0 : Float)))

    // Stroke (outline) text.
    let stroke_text = @t2d.ParagraphBuilder::new()
      .add_text(
        "Stroke",
        style=@t2d.TextStyle::new(
          font=font,
          font_size=(48.0 : Float),
          foreground_paint=@t2d.Paint::stroke(@t2d.Color::from_rgba8(120, 230, 180), (1.5 : Float)),
        ),
      )
      .build()
    stroke_text.layout((380.0 : Float))
    c.draw_paragraph(stroke_text, @t2d.Point::new((24.0 : Float), (180.0 : Float)))

    // Decoration styles.
    let styles : Array[(@t2d.TextDecorationStyle, String)] = [
      (@t2d.TextDecorationStyle::Wavy, "wavy underline"),
      (@t2d.TextDecorationStyle::Dashed, "dashed underline"),
      (@t2d.TextDecorationStyle::Dotted, "dotted underline"),
      (@t2d.TextDecorationStyle::Double, "double line-through"),
    ]
    let mut dy = (250.0 : Float)
    for pair in styles {
      let (st, label) = pair
      let through = st == @t2d.TextDecorationStyle::Double
      let p = @t2d.ParagraphBuilder::new()
        .add_text(
          label,
          style=@t2d.TextStyle::new(
            font=font,
            font_size=(20.0 : Float),
            color=@t2d.Color::from_rgba8(210, 220, 235),
            decoration=@t2d.TextDecoration::new(
              underline=!through,
              line_through=through,
              style=st,
              color=@t2d.Color::from_rgba8(255, 150, 90),
            ),
          ),
        )
        .build()
      p.layout((380.0 : Float))
      c.draw_paragraph(p, @t2d.Point::new((24.0 : Float), dy))
      dy = dy + (34.0 : Float)
    }

    // TextBlob: snapshot a laid-out paragraph and replay it without reshaping.
    let source = @t2d.ParagraphBuilder::new()
      .add_text(
        "Static label reused every frame",
        style=@t2d.TextStyle::new(
          font=font,
          font_size=(18.0 : Float),
          color=@t2d.Color::from_rgba8(180, 210, 255),
        ),
      )
      .build()
    source.layout((380.0 : Float))
    let blob = source.to_text_blob()
    let replay = @t2d.Paragraph::from_text_blob(blob)
    let blob_ok = blob.glyph_count() == source.placed_glyphs().length() &&
      replay.placed_glyphs().length() == source.placed_glyphs().length()
    c.draw_text_blob(blob, @t2d.Point::new((436.0 : Float), (260.0 : Float)))

    let dl = c.finish()
    let renderer = @t2d.Renderer2D::new(dev)
    let rt = dev.create_render_target(w, h, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    renderer.render_offscreen(rt, dl, clear_color=@t2d.Color::from_rgba8(16, 18, 28))
    let px = @exwin_rhi.read_texture(rt)
    opts.capture(w, h, px)

    // Colorful pixels prove the gradient paint rendered; orange pixels prove
    // decoration lines rendered.
    let mut colorful = 0
    let mut orange = 0
    let mut i = 0
    while i + 3 < px.length() {
      let r = px[i].to_int()
      let g = px[i + 1].to_int()
      let b = px[i + 2].to_int()
      let mx = @tmath.max_f(Float::from_int(r), @tmath.max_f(Float::from_int(g), Float::from_int(b)))
      let mn = @tmath.min_f(Float::from_int(r), @tmath.min_f(Float::from_int(g), Float::from_int(b)))
      if mx - mn > (60.0 : Float) && mx > (120.0 : Float) {
        colorful = colorful + 1
      }
      if r > 180 && g > 90 && g < 190 && b < 130 {
        orange = orange + 1
      }
      i = i + 4
    }
    let errs = dev.validation_errors()
    println(
      "{\"blob\":\{blob_ok},\"colorful\":\{colorful},\"orange\":\{orange},\"errs\":\{errs}}",
    )
    let ok = blob_ok && colorful > 100 && orange > 30 && errs == 0
    if ok {
      println(
        "[2d/typography-gallery] OK — gamma themes + subpixel + gradient/stroke + decorations + TextBlob, colorful=\{colorful}, orange=\{orange}, 0 validation errors",
      )
    } else {
      println(
        "[2d/typography-gallery] FAIL — blob=\{blob_ok} colorful=\{colorful} orange=\{orange} errs=\{errs}",
      )
    }
    if show_win {
      let sc = @exwin_rhi.open(
        dev,
        opts,
        depth=true,
        depth_format=@rhi.TextureFormat::Depth24Stencil8,
        clear_color=@t2d.Color::from_rgba8(16, 18, 28).to_clear_color(),
      )
      while @exwin_rhi.next_frame_async(sc) {
        renderer.render_swapchain(sc, @exwin_2d.fit(dl, w, h, sc), clear_color=@t2d.Color::from_rgba8(16, 18, 28))
      }
      sc.destroy()
    }
    rt.destroy()
    renderer.destroy()
    dev.destroy()
  } catch {
    err => println("[2d/typography-gallery] FAIL — \{err}")
  }
}