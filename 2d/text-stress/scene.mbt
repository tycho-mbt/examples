// Text stress test, two phases:
//   1. ~8,000 glyphs across 40 fractional sizes per script, Latin (DejaVu
//      Sans) and CJK (Droid Sans Fallback), in a single frame.
//   2. 200 frames of dynamic size scaling over 4,200 unique CJK ideographs
//      (U+4E00..U+5F67): a sliding 240-char window re-rasterizes at a
//      frame-dependent size, forcing steady plot-LRU eviction.
// Both phases must keep atlas_resets == 0 (no full-page reset thrashing, M4
// design doc 6.2); phase 2 additionally requires plot evictions to actually
// happen and a post-eviction ink probe to verify glyphs still sample valid
// atlas regions (the 3-frame safety window prevents in-flight tearing).
// Headless assertions by default; --window for live preview, --screenshot <path> for PNG.

///|
fn load_font(bytes : Bytes) -> @t2d.FontFace {
  if bytes.length() == 0 {
    return @t2d.FontFace::builtin()
  }
  match @t2d.FontFace::from_ttf_bytes(bytes) {
    Some(f) => f
    None => @t2d.FontFace::builtin()
  }
}

///|
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("2d/text-stress")
    let show_win = opts.window
    let dev = @exwin_rhi.open_device(opts)
    let font_en = load_font(@fonts.latin())
    let font_zh = load_font(@fonts.cjk())
    let en = "The quick brown fox jumps over the lazy dog 0123456789 The quick brown fox jumps over the lazy dog 0123456789"
    let zh = "永和九年岁在癸丑暮春之初会于会稽山阴之兰亭修禊事也群贤毕至少长咸集此地有崇山峻岭茂林修竹又有清流激湍映带左右引以为流觞曲水列坐其次虽无丝竹管弦之盛一觞一咏亦足以畅叙幽情是日也天朗气清惠风和畅仰观宇宙之大俯察品类之盛"
    let w = 800
    let h = 600
    let c = @t2d.Canvas::new()
    c.clear(@t2d.Color::from_rgba8(16, 20, 30))
    for i = 0; i < 40; i = i + 1 {
      let size = (8.0 : Float) + Float::from_int(i) * (0.5 : Float)
      let para = @t2d.ParagraphBuilder::new()
        .add_text(
          en,
          style=@t2d.TextStyle::new(
            font=font_en,
            font_size=size,
            color=@t2d.Color::from_rgba8(220, 230, 245),
          ),
        )
        .build()
      para.layout((180.0 : Float))
      c.draw_paragraph(
        para,
        @t2d.Point::new(
          Float::from_int(20 + (i % 4) * 190),
          Float::from_int(20 + (i / 4) * 28),
        ),
      )
    }
    for i = 0; i < 40; i = i + 1 {
      let size = (8.0 : Float) + Float::from_int(i) * (0.5 : Float)
      let para = @t2d.ParagraphBuilder::new()
        .add_text(
          zh,
          style=@t2d.TextStyle::new(
            font=font_zh,
            font_size=size,
            color=@t2d.Color::from_rgba8(240, 225, 200),
          ),
        )
        .build()
      para.layout((180.0 : Float))
      c.draw_paragraph(
        para,
        @t2d.Point::new(
          Float::from_int(20 + (i % 4) * 190),
          Float::from_int(320 + (i / 4) * 28),
        ),
      )
    }
    let dl = c.finish()
    let renderer = @t2d.Renderer2D::new(dev)
    let rt = dev.create_render_target(w, h, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    renderer.render_offscreen( rt,dl, clear_color=@t2d.Color::from_rgba8(16, 20, 30))
    if opts.screenshot != "" {
      let px = @exwin_rhi.read_texture(rt)
      opts.capture(w, h, px)
    }
    let st = renderer.stats()
    println(
      "{\"glyphs\":\{st.glyph_entries},\"resets\":\{st.atlas_resets},\"overflows\":\{st.atlas_overflows},\"prims\":\{st.prims}}",
    )
    let mut ok = st.glyph_entries > 2500 &&
      st.atlas_resets == 0 &&
      st.atlas_overflows == 0 &&
      st.prims >= 6000

    // Phase 2: 4,200 unique CJK ideographs, 200 frames of dynamic scaling.
    // Sizes stay below the MSDF threshold (48px) so every (char, size) pair
    // rasterizes its own bitmap and the glyph atlas churns continuously.
    let corpus_n = 4200
    let window_n = 240
    let frames = 200
    let corpus : Array[Char] = []
    for i = 0; i < corpus_n; i = i + 1 {
      corpus.push((0x4E00 + i).unsafe_to_char())
    }
    let bg = @t2d.Color::from_rgba8(16, 20, 30)
    for f = 0; f < frames; f = f + 1 {
      let size = (10.0 : Float) + Float::from_int(f % 16) * (1.25 : Float)
      let start = (f * window_n) % corpus_n
      let win : Array[Char] = []
      for j = 0; j < window_n; j = j + 1 {
        win.push(corpus[(start + j) % corpus_n])
      }
      let para = @t2d.ParagraphBuilder::new()
        .add_text(
          String::from_array(win),
          style=@t2d.TextStyle::new(
            font=font_zh,
            font_size=size,
            color=@t2d.Color::from_rgba8(240, 225, 200),
          ),
        )
        .build()
      para.layout((760.0 : Float))
      let c2 = @t2d.Canvas::new()
      c2.clear(bg)
      c2.draw_paragraph(para, @t2d.Point::new((20.0 : Float), (20.0 : Float)))
      renderer.render_offscreen(rt, c2.finish(), clear_color=bg)
    }
    let st2 = renderer.stats()
    println(
      "{\"frames\":\{frames},\"glyphs\":\{st2.glyph_entries},\"resets\":\{st2.atlas_resets},\"full_resets\":\{st2.atlas_full_resets},\"overflows\":\{st2.atlas_overflows},\"plot_evictions\":\{st2.plot_evictions}}",
    )
    ok = ok &&
      st2.atlas_resets == 0 &&
      st2.atlas_full_resets == 0 &&
      st2.atlas_overflows == 0 &&
      st2.plot_evictions > 0 &&
      st2.glyph_entries > 4000

    // Post-eviction ink probe: corpus chars 一丁七万丈三上下 were last drawn
    // in frame 140 at 25px; their plots have long been recycled, so this
    // exercises the touch-fail -> re-rasterize path and must still produce
    // ink (a torn or stale atlas region would read back empty/garbage).
    let probe_idx = [0, 1, 3, 7, 8, 9, 10, 11]
    let probe_chars : Array[Char] = []
    for i in probe_idx {
      probe_chars.push(corpus[i])
    }
    let probe_para = @t2d.ParagraphBuilder::new()
      .add_text(
        String::from_array(probe_chars),
        style=@t2d.TextStyle::new(
          font=font_zh,
          font_size=(25.0 : Float),
          color=@t2d.Color::from_rgba8(240, 225, 200),
        ),
      )
      .build()
    probe_para.layout((760.0 : Float))
    let c3 = @t2d.Canvas::new()
    c3.clear(bg)
    c3.draw_paragraph(probe_para, @t2d.Point::new((20.0 : Float), (20.0 : Float)))
    renderer.render_offscreen(rt, c3.finish(), clear_color=bg)
    let px = @exwin_rhi.read_texture(rt)
    let mut ink = 0
    for y = 20; y < 70; y = y + 1 {
      for x = 20; x < 420; x = x + 1 {
        if px[(y * w + x) * 4].to_int() > 100 {
          ink = ink + 1
        }
      }
    }
    ok = ok && ink > 200

    let errs = dev.validation_errors()
    ok = ok && errs == 0
    if ok {
      println(
        "[2d/text-stress] OK — \{st.glyph_entries} static glyph entries, \{frames} dynamic frames over \{corpus_n} CJK chars (\{st2.glyph_entries} entries, \{st2.plot_evictions} plot evictions), ink=\{ink}, 0 atlas resets/overflows, 0 validation errors",
      )
    } else {
      println(
        "[2d/text-stress] FAIL — glyphs=\{st.glyph_entries}/\{st2.glyph_entries} resets=\{st2.atlas_resets} full_resets=\{st2.atlas_full_resets} overflows=\{st2.atlas_overflows} evictions=\{st2.plot_evictions} ink=\{ink} errs=\{errs}",
      )
    }
    if show_win {
      let cc = @t2d.Color::from_rgba8(16, 20, 30)
      let sc = @exwin_rhi.open(
        dev,
        opts,
        depth=true,
        depth_format=@rhi.TextureFormat::Depth24Stencil8,
        clear_color=cc.to_clear_color(),
      )
      while @exwin_rhi.next_frame_async(sc) {
        renderer.render_swapchain(
          sc,
          @exwin_2d.fit(dl, w, h, sc),
          clear_color=@t2d.Color::from_rgba8(16, 20, 30),
        )
      }
      sc.destroy()
    }

    rt.destroy()
    renderer.destroy()
    dev.destroy()
  } catch {
    err => println("[2d/text-stress] FAIL — \{err}")
  }
}
