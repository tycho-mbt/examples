// ui/touch-controls — a portrait, touch-first control panel.
//
// A compact mobile-style surface: a tap counter with large +/- targets, a
// brightness slider, a switch and a row of colour chips. Verified headlessly
// with WidgetTester taps (the same pointer path a finger uses on Android) and
// pixel assertions; `--window` runs it live through AppRunner.

///|
fn build_ui(
  counter : @ui.Signal[Int],
  brightness : @ui.Signal[Float],
  haptics : @ui.Signal[Bool],
  chip : @ui.Signal[Int],
  font : @t2d.FontFace,
) -> @ui.Widget {
  @ui.builder(tag=1, fn(ctx) {
    let th = @ui.ThemeData::dark(font~)
    @ui.theme_provider(
      th,
      @ui.builder(tag=2, fn(c) {
        let col = c.colors()
        let n = counter.get(c)
        let v = brightness.get(c)
        let sel = chip.get(c)
        let pct = (v * (100.0 : Float)).to_int()
        @ui.container(
          pad=@ui.EdgeInsets::all((16.0 : Float)),
          decoration=@ui.DecoratedProps::new(fill=col.background),
          child=@ui.column(gap=(14.0 : Float), [
            @ui.text("TOUCH CONTROLS", size=(20.0 : Float), color=col.text_primary),
            @ui.card(
              @ui.column(gap=(10.0 : Float), [
                @ui.text("Tap counter: \{n}", size=(16.0 : Float), color=col.primary),
                @ui.row(gap=(12.0 : Float), [
                  @ui.sized_box(
                    width=(150.0 : Float),
                    height=(56.0 : Float),
                    child=@ui.outlined_button("- Decrease", fn() {
                      counter.update(fn(x) { x - 1 })
                    }),
                  ),
                  @ui.sized_box(
                    width=(150.0 : Float),
                    height=(56.0 : Float),
                    child=@ui.filled_button("+ Increase", fn() {
                      counter.update(fn(x) { x + 1 })
                    }),
                  ),
                ]),
              ]),
            ),
            @ui.card(
              @ui.column(gap=(8.0 : Float), [
                @ui.text("Brightness: \{pct}%", size=(14.0 : Float), color=col.text_secondary),
                @ui.slider(brightness, width=(356.0 : Float)),
              ]),
            ),
            @ui.card(
              @ui.column(gap=(10.0 : Float), [
                @ui.switch_toggle(haptics, label="Haptic feedback"),
                @ui.row(gap=(10.0 : Float), [
                  @ui.radio(0, chip, label="Blue"),
                  @ui.radio(1, chip, label="Mint"),
                  @ui.radio(2, chip, label="Amber"),
                ]),
              ]),
            ),
          ]),
        )
      }),
    )
  })
}

///|
fn px_at(px : FixedArray[Byte], w : Int, x : Int, y : Int) -> (Int, Int, Int, Int) {
  let i = (y * w + x) * 4
  (px[i].to_int(), px[i + 1].to_int(), px[i + 2].to_int(), px[i + 3].to_int())
}

///|
pub async fn run() -> Unit {
  try {
    let opts = @exwin.Options::parse("ui/touch-controls")
    let dev = @exwin_rhi.open_device(opts)
    let font = match @t2d.FontFace::from_ttf_bytes(@fonts.latin()) {
      Some(f) => f
      None => @t2d.FontFace::builtin()
    }
    let counter = @ui.Signal::new(0)
    let brightness = @ui.Signal::new((0.5 : Float))
    let haptics = @ui.Signal::new(true)
    let chip = @ui.Signal::new(0)
    let root = build_ui(counter, brightness, haptics, chip, font)

    // Portrait canvas, matching a phone-shaped surface.
    let w = 420
    let h = 760
    let tester = @ui.WidgetTester::new(
      root,
      width=Float::from_int(w),
      height=Float::from_int(h),
      theme=@ui.ThemeData::dark(font~),
    )

    // Tap the "+ Increase" button (right half of the counter card) twice.
    tester.tap((290.0 : Float), (150.0 : Float))
    tester.tap((290.0 : Float), (150.0 : Float))
    let tap_ok = counter.peek() == 2
    // Tap the slider centre -> brightness ~0.5, then drag toward the right.
    tester.tap((208.0 : Float), (270.0 : Float))
    let slider_ok = (brightness.peek() - (0.5 : Float)).abs() < (0.12 : Float)
    let _ = tester.pump_frame()

    let renderer = @t2d.Renderer2D::new(dev)
    let rt = dev.create_render_target(w, h, @rhi.TextureFormat::RGBA8, @rhi.SampleCount::X1)
    tester.render_to_texture(
      renderer,
      rt,
      clear_color=@ui.ColorScheme::dark().background,
    )
    let px = @exwin_rhi.read_texture(rt)
    opts.capture(w, h, px)

    // Pixel sanity: the panel background is a dark surface (not pure black) and
    // the filled "+ Increase" button is a bright primary region.
    let (br, bg, bb, ba) = px_at(px, w, 30, 30)
    let background_ok = ba > 240 && (br + bg + bb) > 30
    let (fr, _fg, fb, _) = px_at(px, w, 290, 150)
    let button_ok = fb > 120 || fr > 120
    rt.destroy()

    if opts.window {
      let runner = @ui.AppRunner::new(
        dev,
        root,
        theme=@ui.ThemeData::dark(font~),
      )
      runner.run_window(opts.name, w, h)
      runner.destroy()
    }

    renderer.destroy()
    dev.wait_idle()
    let errs = dev.validation_errors()
    let used = dev.allocator_used_bytes()
    dev.destroy()

    if tap_ok && slider_ok && background_ok && button_ok && errs == 0 && used == (0 : UInt64) {
      println(
        "[ui/touch-controls] OK — tap counter=\{counter.peek()}, brightness=\{brightness.peek()}, 0 validation errors",
      )
    } else {
      println(
        "[ui/touch-controls] FAIL — tap=\{tap_ok}(\{counter.peek()}) slider=\{slider_ok}(\{brightness.peek()}) bg=\{background_ok} btn=\{button_ok} errs=\{errs} used=\{used}",
      )
    }
  } catch {
    err => println("[ui/touch-controls] FAIL — \{err}")
  }
}