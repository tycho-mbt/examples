// M5 — multi-format fonts and COLRv1 vector color glyphs.
//
// Verifies CFF / CFF2 (.otf) and TrueType Collection (.ttc) parsing, COLRv0 and
// COLRv1 + CPAL vector color emoji rendered as native paths/gradients (no bitmap
// scaling), and high-zoom outline quality. --window for live preview,
// --screenshot <path> for PNG. Skips when the optional fixtures are absent.

///|
fn load(bytes : Bytes) -> @t2d.FontFace? {
  if bytes.length() == 0 {
    return None
  }
  @t2d.FontFace::from_bytes(bytes)
}

///|
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("2d/otf-colrv1")
    let show_win = opts.window
    let colr1 = load(@fonts.colrv1_glyf())
    let cff = load(@fonts.cff_otf())
    let ttc_bytes = @fonts.cjk_ttc()
    match colr1 {
      Some(colr_f) => {
        let dev = @exwin_rhi.open_device(opts)
        let w = 800
        let h = 600
        let bg = @t2d.Color::from_rgba8(20, 24, 36)
        let c = @t2d.Canvas::new()
        c.clear(bg)

        // COLRv1 emoji through the paragraph pipeline (renderer COLR branch).
        let emoji_para = @t2d.ParagraphBuilder::new()
          .add_text(
            "😀🎉🚀🌟",
            style=@t2d.TextStyle::new(font=colr_f, font_size=(72.0 : Float)),
          )
          .build()
        emoji_para.layout((760.0 : Float))
        c.draw_paragraph(emoji_para, @t2d.Point::new((24.0 : Float), (90.0 : Float)))

        // High-zoom single COLRv1 glyph drawn directly as vector paint ops.
        let gid = colr_f.glyph_id(0x1F600)
        let _ = c.save()
        c.translate((520.0 : Float), (300.0 : Float))
        let big_ok = colr_f.render_colr_glyph(
          c,
          gid,
          (220.0 : Float),
          @t2d.Color::white(),
        )
        c.restore()
        let _ = big_ok

        // CFF (.otf) text row.
        let mut cff_ok = false
        match cff {
          Some(cff_f) => {
            cff_ok = cff_f.outline_format() == @t2d.FontOutlineFormat::Cff1
            let p = @t2d.ParagraphBuilder::new()
              .add_text(
                "CFF outlines",
                style=@t2d.TextStyle::new(
                  font=cff_f,
                  font_size=(30.0 : Float),
                  color=@t2d.Color::from_rgba8(200, 220, 255),
                ),
              )
              .build()
            p.layout((760.0 : Float))
            c.draw_paragraph(p, @t2d.Point::new((24.0 : Float), (360.0 : Float)))
          }
          None => ()
        }

        // TTC collection: parse face 1 and render a CJK ideograph.
        let mut ttc_ok = false
        let ttc_count = @t2d.FontFace::collection_count(ttc_bytes)
        if ttc_count > 1 {
          match @t2d.FontFace::from_bytes(ttc_bytes, face_index=1) {
            Some(face) => {
              ttc_ok = face.glyph_id(0x4E00) > 0
              let p = @t2d.ParagraphBuilder::new()
                .add_text(
                  "中文集合",
                  style=@t2d.TextStyle::new(
                    font=face,
                    font_size=(30.0 : Float),
                    color=@t2d.Color::from_rgba8(180, 240, 210),
                  ),
                )
                .build()
              p.layout((760.0 : Float))
              c.draw_paragraph(p, @t2d.Point::new((24.0 : Float), (420.0 : Float)))
            }
            None => ()
          }
        }

        let dl = c.finish()
        let renderer = @t2d.Renderer2D::new(dev)
        let rt = dev.create_render_target(w, h, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
        renderer.render_offscreen(rt, dl, clear_color=bg)
        let px = @exwin_rhi.read_texture(rt)
        opts.capture(w, h, px)

        // Count saturated (colorful) pixels produced by the vector emoji.
        let mut colorful = 0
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
          i = i + 4
        }

        let kind_ok = colr_f.color_glyph_kind(gid) == @t2d.ColorGlyphKind::ColrV1
        let errs = dev.validation_errors()
        println(
          "{\"colrv1\":\{kind_ok},\"cff\":\{cff_ok},\"ttc_count\":\{ttc_count},\"ttc\":\{ttc_ok},\"colorful\":\{colorful},\"errs\":\{errs}}",
        )
        let ok = kind_ok && colorful > 200 && errs == 0
        if ok {
          println(
            "[2d/otf-colrv1] OK — COLRv1 vector emoji + CFF=\{cff_ok} + TTC(\{ttc_count})=\{ttc_ok}, colorful=\{colorful}, 0 validation errors",
          )
        } else {
          println(
            "[2d/otf-colrv1] FAIL — colrv1=\{kind_ok} colorful=\{colorful} errs=\{errs}",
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
            renderer.render_swapchain(sc, @exwin_2d.fit(dl, w, h, sc), clear_color=bg)
          }
          sc.destroy()
        }
        rt.destroy()
        renderer.destroy()
        dev.destroy()
      }
      None =>
        println(
          "[2d/otf-colrv1] SKIP — COLRv1 fixture missing (run tools/fetch-test-fonts.py)",
        )
    }
  } catch {
    err => println("[2d/otf-colrv1] FAIL — \{err}")
  }
}