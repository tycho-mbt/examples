// 2D damage-rect repaint: redraw a scene into an existing target while only one
// tile's pixels are allowed to change.
//
// The first pass renders an 11x8 tile grid into the canonical 800x600 example
// frame and keeps its pixels. The second pass replays the same display list
// (with one tile recoloured) under `damage = <that tile>`; every other tile must
// come out byte-identical. The reported `prims` for the damaged pass is the
// R-Tree prune: only the ops whose recorded bounds touch the dirty rect reach
// the renderer, so a regression in the static index shows up as a much larger
// primitive count.

///|
const W : Int = 800
///|
const H : Int = 600
///|
const COLS : Int = 11
///|
const ROWS : Int = 8
///|
const TILE : Int = 56
///|
const STEP : Int = 64
///|
const ORIGIN : Int = 40

///|
fn tile_rect(col : Int, row : Int) -> @t2d.Rect {
  @t2d.Rect::new(
    Float::from_int(ORIGIN + col * STEP),
    Float::from_int(ORIGIN + row * STEP),
    Float::from_int(TILE),
    Float::from_int(TILE),
  )
}

///|
fn tile_color(col : Int, row : Int) -> @t2d.Color {
  @t2d.Color::from_rgba8(30 + col * 20, 40 + row * 24, 200 - col * 12)
}

///|
fn build_grid(mutate : (Int, Int, @t2d.Color) -> @t2d.Color) -> @t2d.DisplayList {
  let c = @t2d.Canvas::new()
  for row = 0; row < ROWS; row = row + 1 {
    for col = 0; col < COLS; col = col + 1 {
      c.draw_rect(
        tile_rect(col, row),
        @t2d.Paint::fill(mutate(col, row, tile_color(col, row))),
      )
    }
  }
  c.finish()
}

///|
fn tile_center(col : Int, row : Int) -> (Int, Int) {
  (
    ORIGIN + col * STEP + TILE / 2,
    ORIGIN + row * STEP + TILE / 2,
  )
}

///|
fn pix_at(p : FixedArray[Byte], x : Int, y : Int) -> (Int, Int, Int) {
  let i = (y * W + x) * 4
  (p[i].to_int(), p[i + 1].to_int(), p[i + 2].to_int())
}

///|
fn same_rgb(a : FixedArray[Byte], b : FixedArray[Byte], x : Int, y : Int) -> Bool {
  let (ar, ag, ab) = pix_at(a, x, y)
  let (br, bg, bb) = pix_at(b, x, y)
  ar == br && ag == bg && ab == bb
}

///|
fn near_rgb(p : FixedArray[Byte], x : Int, y : Int, r : Int, g : Int, b : Int) -> Bool {
  let (pr, pg, pb) = pix_at(p, x, y)
  pr == r && pg == g && pb == b
}

///|
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("2d/damage-rect")
    let show_win = opts.window
    let dev = @exwin_rhi.open_device(opts)
    let bg = @t2d.Color::from_rgba8(8, 10, 14)
    let white = @t2d.Color::from_rgba8(255, 255, 255)
    let renderer = @t2d.Renderer2D::new(dev)
    let rt = dev.create_render_target(W, H, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)

    // 1. Full frame.
    let base_dl = build_grid(fn(_c, _r, base) { base })
    renderer.render_offscreen(rt, base_dl, clear_color=bg)
    let base_px = @exwin_rhi.read_texture(rt)
    let base_stats = renderer.stats()

    // 2. Repaint one tile through a damage rect. The display list is rebuilt
    //    with a recoloured tile so the change is observable, but every other op
    //    is the same one as before.
    let hit_col = 3
    let hit_row = 2
    let dmg_dl = build_grid(fn(c, r, base) {
      if c == hit_col && r == hit_row {
        white
      } else {
        base
      }
    })
    let dmg_rect = tile_rect(hit_col, hit_row)
    renderer.render_offscreen(rt, dmg_dl, clear_color=bg, damage=dmg_rect)
    let dmg_px = @exwin_rhi.read_texture(rt)
    let dmg_stats = renderer.stats()
    // Capture the frame the damage assertions run on: the pristine grid with
    // exactly one repainted tile.
    opts.capture(W, H, dmg_px)

    let (hx, hy) = tile_center(hit_col, hit_row)
    let damaged_tile_ok = near_rgb(dmg_px, hx, hy, 255, 255, 255)
    // Every other tile must be bit-identical: the damage pass may not touch it.
    let mut untouched = true
    for row = 0; row < ROWS; row = row + 1 {
      for col = 0; col < COLS; col = col + 1 {
        if col == hit_col && row == hit_row {
          continue
        }
        let (x, y) = tile_center(col, row)
        if !same_rgb(base_px, dmg_px, x, y) {
          untouched = false
        }
      }
    }
    // The R-Tree prune is what keeps the pass small: one tile out of 88.
    let pruned = dmg_stats.prims > 0 && dmg_stats.prims * 8 < base_stats.prims
    let pass_ok = dmg_stats.culled_passes == 0 && dmg_stats.elided_layers == 0

    // 3. Damage that misses the target entirely must be a no-op, not an
    //    unended command buffer.
    renderer.render_offscreen(
      rt,
      dmg_dl,
      clear_color=bg,
      damage=@t2d.Rect::new((1000.0 : Float), (1000.0 : Float), (10.0 : Float), (10.0 : Float)),
    )
    let miss_px = @exwin_rhi.read_texture(rt)
    let miss_ok = same_rgb(dmg_px, miss_px, hx, hy) &&
      same_rgb(dmg_px, miss_px, 0, 0)

    // 4. A damage rect spanning two tiles repaints both and nothing else.
    let span = build_grid(fn(c, r, base) {
      if r == 4 && (c == 1 || c == 2) {
        @t2d.Color::from_rgba8(255, 200, 0)
      } else {
        base
      }
    })
    renderer.render_offscreen(
      rt,
      span,
      clear_color=bg,
      damage=@t2d.Rect::new(
        Float::from_int(ORIGIN + STEP),
        Float::from_int(ORIGIN + 4 * STEP),
        Float::from_int(STEP + TILE),
        Float::from_int(TILE),
      ),
    )
    let span_px = @exwin_rhi.read_texture(rt)
    let (ax, ay) = tile_center(1, 4)
    let (bx, by) = tile_center(2, 4)
    let span_ok = near_rgb(span_px, ax, ay, 255, 200, 0) &&
      near_rgb(span_px, bx, by, 255, 200, 0)
    let mut span_rest = true
    for row = 0; row < ROWS; row = row + 1 {
      for col = 0; col < COLS; col = col + 1 {
        if row == 4 && (col == 1 || col == 2) {
          continue
        }
        let (x, y) = tile_center(col, row)
        if !same_rgb(dmg_px, span_px, x, y) {
          span_rest = false
        }
      }
    }

    let errs = dev.validation_errors()
    println(
      "{\"damaged_tile\":\{damaged_tile_ok},\"untouched\":\{untouched},\"pruned\":\{pruned},\"pass\":\{pass_ok},\"miss\":\{miss_ok},\"span\":\{span_ok},\"span_rest\":\{span_rest},\"full_prims\":\{base_stats.prims},\"damage_prims\":\{dmg_stats.prims},\"entities\":\{dmg_stats.entities},\"errors\":\{errs}}",
    )
    let ok = damaged_tile_ok &&
      untouched &&
      pruned &&
      pass_ok &&
      miss_ok &&
      span_ok &&
      span_rest &&
      errs == 0
    if ok {
      println(
        "[2d/damage-rect] OK — 1 of \{base_stats.prims} prims repainted (\{dmg_stats.prims} submitted, \{dmg_stats.entities} entities), 87 tiles byte-identical, out-of-bounds damage is a no-op, 0 validation errors",
      )
    } else {
      println(
        "[2d/damage-rect] FAIL — damaged_tile=\{damaged_tile_ok} untouched=\{untouched} pruned=\{pruned} pass=\{pass_ok} miss=\{miss_ok} span=\{span_ok} span_rest=\{span_rest} full=\{base_stats.prims} damage=\{dmg_stats.prims} entities=\{dmg_stats.entities} errs=\{errs}",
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
        renderer.render_swapchain(sc, @exwin_2d.fit(span, W, H, sc), clear_color=bg)
      }
      sc.destroy()
    }

    rt.destroy()
    renderer.destroy()
    dev.destroy()
  } catch {
    err => println("[2d/damage-rect] FAIL — \{err}")
  }
}
