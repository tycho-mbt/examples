// The flag contract is the only thing every example agrees on, so it is tested
// rather than documented twice.

///|
test "size parsing accepts the documented forms" {
  assert_eq(parse_size("1280x720"), Some((1280, 720)))
  assert_eq(parse_size("800X600"), Some((800, 600)))
  assert_eq(parse_size("640*480"), Some((640, 480)))
}

///|
test "size parsing rejects malformed values" {
  assert_eq(parse_size(""), None)
  assert_eq(parse_size("800"), None)
  assert_eq(parse_size("800x"), None)
  assert_eq(parse_size("x600"), None)
  assert_eq(parse_size("800x600x2"), None)
  assert_eq(parse_size("800px600"), None)
  assert_eq(parse_size("0x600"), None)
}

///|
test "defaults are the shared 800x600 policy" {
  let opts = Options::parse("rhi/triangle")
  assert_eq(opts.name, "rhi/triangle")
  assert_eq(opts.width, DEFAULT_WIDTH)
  assert_eq(opts.height, DEFAULT_HEIGHT)
  assert_eq(opts.backend, "")
  assert_eq(opts.frames, -1)
}

///|
test "--size overrides the canonical window size" {
  let base = Options::parse("2d/msdf")
  assert_eq(base.width, DEFAULT_WIDTH)
  assert_eq(base.height, DEFAULT_HEIGHT)
  let opts = base.with_args(["exe", "--size", "1920x1080"])
  assert_eq(opts.width, 1920)
  assert_eq(opts.height, 1080)
}

///|
test "only the space-separated value forms are accepted" {
  let opts = Options::parse("rhi/triangle").with_args([
    "exe", "--screenshot=out.png", "--size=1024x768", "--backend=webgpu",
  ])
  assert_eq(opts.screenshot, "")
  assert_eq(opts.width, DEFAULT_WIDTH)
  assert_eq(opts.height, DEFAULT_HEIGHT)
  assert_eq(opts.backend, "")
}

///|
test "--screenshot, --backend, and --frames take the next argument" {
  let opts = Options::parse("rhi/triangle").with_args([
    "exe", "--screenshot", "out.png", "--backend", "webgpu", "--frames", "3",
  ])
  assert_eq(opts.screenshot, "out.png")
  assert_eq(opts.backend, "webgpu")
  assert_eq(opts.frames, 3)
}

///|
test "--window is the only window flag" {
  let opts = Options::parse("rhi/triangle").with_args(["exe", "--window"])
  assert_true(opts.window)
  for legacy in ["-w", "--show", "--screen"] {
    let ignored = Options::parse("rhi/triangle").with_args(["exe", legacy])
    assert_false(ignored.window)
  }
}

///|
test "headless is the default and unknown flags are ignored" {
  let opts = Options::parse("rhi/triangle").with_args(["exe", "--unknown-flag", "3"])
  assert_false(opts.window)
  assert_eq(opts.screenshot, "")
  assert_eq(opts.width, DEFAULT_WIDTH)
  assert_eq(opts.frames, -1)
}

///|
test "every screenshot size fits the canonical frame" {
  assert_eq(fit_size(800, 600), (800, 600))
  assert_eq(fit_size(1920, 1080), (800, 450))
  assert_eq(fit_size(960, 320), (800, 266))
  assert_eq(fit_size(128, 128), (600, 600))
  assert_eq(fit_size(480, 320), (800, 533))
  assert_eq(fit_size(400, 300), (800, 600))
  assert_eq(fit_size(0, 0), (800, 600))
  assert_eq(fit_size(2000, 1), (800, 1))
}

///|
test "letterbox centres a 16:9 frame with black bars" {
  let w = 1920
  let h = 1080
  let px = FixedArray::make(w * h * 4, (0 : Byte))
  for i = 0; i < w * h; i = i + 1 {
    px[i * 4] = (200 : Byte)
    px[i * 4 + 1] = (100 : Byte)
    px[i * 4 + 2] = (50 : Byte)
    px[i * 4 + 3] = (255 : Byte)
  }
  let out = letterbox(w, h, px)
  assert_eq(out.length(), DEFAULT_WIDTH * DEFAULT_HEIGHT * 4)
  let top = (10 * DEFAULT_WIDTH + 400) * 4
  assert_eq(out[top].to_int(), 0)
  let mid = (300 * DEFAULT_WIDTH + 400) * 4
  assert_eq(out[mid].to_int(), 200)
  assert_eq(out[mid + 1].to_int(), 100)
  assert_eq(out[mid + 3].to_int(), 255)
}

///|
test "letterbox pills a square frame sideways and honours bgra" {
  let w = 128
  let h = 128
  let px = FixedArray::make(w * h * 4, (0 : Byte))
  for i = 0; i < w * h; i = i + 1 {
    px[i * 4] = (10 : Byte)
    px[i * 4 + 2] = (240 : Byte)
    px[i * 4 + 3] = (255 : Byte)
  }
  let out = letterbox(w, h, px, bgra=true)
  let left_bar = (300 * DEFAULT_WIDTH + 40) * 4
  assert_eq(out[left_bar].to_int(), 0)
  let mid = (300 * DEFAULT_WIDTH + 400) * 4
  assert_eq(out[mid].to_int(), 240)
  assert_eq(out[mid + 2].to_int(), 10)
}

///|
test "letterbox keeps an undersized buffer black" {
  let out = letterbox(10, 10, FixedArray::make(4, (0 : Byte)))
  assert_eq(out.length(), DEFAULT_WIDTH * DEFAULT_HEIGHT * 4)
  let mut lit = 0
  for i = 0; i < out.length(); i = i + 1 {
    if out[i] != (0 : Byte) {
      lit = lit + 1
    }
  }
  assert_eq(lit, 0)
}

///|
test "pixel verification helpers work identically across targets" {
  let px = FixedArray::make(16 * 16 * 4, (0 : Byte))
  px[(2 * 16 + 3) * 4] = (250 : Byte)
  px[(2 * 16 + 3) * 4 + 1] = (120 : Byte)
  px[(2 * 16 + 3) * 4 + 2] = (30 : Byte)
  px[(2 * 16 + 3) * 4 + 3] = (255 : Byte)
  assert_eq(pixel_rgb(px, 16, 3, 2), (250, 120, 30))
  assert_true(close_to(pixel_rgb(px, 16, 3, 2), (255, 120, 28), 6))
  assert_eq(count_nonzero_rgb(px), 1)
  assert_eq(pixel_diff(px, px, 0), 0)
  assert_true(windowed_ssim(px, px, 16, 16) >= 0.999)
}

///|
test "the help text names every flag and the default size" {
  let text = usage("rhi/triangle")
  assert_true(text.contains("rhi/triangle"))
  assert_true(text.contains("--window"))
  assert_true(text.contains("--screenshot"))
  assert_true(text.contains("--size"))
  assert_true(text.contains("--backend"))
  assert_true(text.contains("--frames"))
  assert_true(text.contains("--help"))
  assert_true(text.contains("800x600"))
}
