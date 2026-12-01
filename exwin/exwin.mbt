// Unified window / CLI / verification policy shared by every Tycho example.
//
// Everything CLI-shaped lives here, so one contract covers the low-level native
// API suites, the unified cross-backend RHI demos and the 2D/3D/UI layers on
// Linux, Windows, macOS and Browser (WebGPU):
//
//   --window                         open an interactive window (TYCHO_WINDOW=1)
//   --screenshot <path>              save the verified frame as PNG
//                                    (TYCHO_SCREENSHOT=<path>)
//   --size <W>x<H>                   override the window size
//   --backend <auto|vulkan|dx12|webgpu|metal>
//                                    select the RHI backend (TYCHO_BACKEND=<name>)
//   --frames <N>                     stop after N frames in interactive mode
//                                    (TYCHO_FRAMES=<N>)
//   --help                           print the contract above and exit 0
//
// Without `--window` an example runs headless: it renders offscreen, asserts
// the pixels and prints one `OK — …` / `FAIL — …` line, so a GPU-less CI runner
// can verify it. With `--window` it opens a `DEFAULT_WIDTH`x`DEFAULT_HEIGHT`
// window whose title is the example path, and closes on the window button or
// Esc.
//
// Every example therefore presents and captures the *same* 800x600 frame, even
// when its verification canvas has another size: `--screenshot` letterboxes the
// rendered pixels into 800x600 (aspect preserved, never cropped or stretched),
// so native and browser exports share the exact same canonical frame.

/// The one window and screenshot size every example uses.
pub const DEFAULT_WIDTH : Int = 800

///|
pub const DEFAULT_HEIGHT : Int = 600

///|
/// What an example learned from the command line (or browser environment/query).
///
/// `name` doubles as the window title and the log tag (`[rhi/triangle]`), so a
/// window can always be traced back to the folder it came from.
pub(all) struct Options {
  name : String
  width : Int
  height : Int
  window : Bool
  screenshot : String
  backend : String
  frames : Int
}

///|
/// The contract above, ready to print.
pub fn usage(name : String) -> String {
  let dw = DEFAULT_WIDTH
  let dh = DEFAULT_HEIGHT
  "usage: \{name} [--window] [--screenshot <path>] [--size <W>x<H>] [--backend <name>] [--frames <N>]\n\n" +
  "  --window\n" +
  "      open an interactive window (window button or Esc closes it);\n" +
  "      env: TYCHO_WINDOW=1\n" +
  "  --screenshot <path>\n" +
  "      write the verified frame as a \{dw}x\{dh} PNG (letterboxed to that\n" +
  "      size when the canvas differs); env: TYCHO_SCREENSHOT=<path>\n" +
  "  --size <W>x<H>\n" +
  "      window size in pixels, default \{dw}x\{dh}\n" +
  "  --backend <auto|vulkan|dx12|webgpu|metal>\n" +
  "      select the RHI backend; env: TYCHO_BACKEND=<name>\n" +
  "  --frames <N>\n" +
  "      stop after N frames in interactive mode (-1 = unlimited); env: TYCHO_FRAMES=<N>\n" +
  "  --help\n" +
  "      print this help\n\n" +
  "Without --window the example runs headless: it renders offscreen, asserts\n" +
  "its pixels and prints a single `OK — …` or `FAIL — …` line."
}

///|
/// Read an environment variable across native (`@env.get_env_var`) and browser
/// (`globalThis.__tycho_env` / URL query parameters).
pub fn get_env(key : String) -> String {
  platform_env_var(key)
}

///|
/// Parse the shared flags for `name`.
///
/// The window is always `DEFAULT_WIDTH`x`DEFAULT_HEIGHT`; `--size` is the only
/// way to change it, so every example opens the same window and every capture
/// has the same size.
pub fn Options::parse(name : String) -> Options {
  let env_size = env_var("TYCHO_SIZE")
  let (init_w, init_h) = match parse_size(env_size) {
    Some(sz) => sz
    None => (DEFAULT_WIDTH, DEFAULT_HEIGHT)
  }
  let init_frames = match parse_nonneg_int(env_var("TYCHO_FRAMES")) {
    Some(n) => n
    None => -1
  }
  let base = {
    name,
    width: init_w,
    height: init_h,
    window: env_truthy("TYCHO_WINDOW"),
    screenshot: env_var("TYCHO_SCREENSHOT"),
    backend: env_var("TYCHO_BACKEND"),
    frames: init_frames,
  }
  base.with_args(platform_args())
}

///|
/// The same flags, resolved from an explicit argument vector (tests and tools).
fn Options::with_args(self : Options, args : Array[String]) -> Options {
  let mut window = self.window
  let mut screenshot = self.screenshot
  let mut width = self.width
  let mut height = self.height
  let mut backend = self.backend
  let mut frames = self.frames
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--window" {
      window = true
    } else if a == "--help" {
      println(usage(self.name))
      platform_exit(0)
    } else if a == "--screenshot" {
      if i + 1 < args.length() {
        i = i + 1
        screenshot = args[i]
      } else {
        eprintln("[" + self.name + "] --screenshot needs a path; ignoring")
      }
    } else if a == "--size" {
      if i + 1 < args.length() {
        i = i + 1
        match parse_size(args[i]) {
          Some(size) => {
            width = size.0
            height = size.1
          }
          None =>
            eprintln(
              "[" + self.name + "] --size " + args[i] + " is not <W>x<H>; ignoring",
            )
        }
      } else {
        eprintln("[" + self.name + "] --size needs <W>x<H>; ignoring")
      }
    } else if a == "--backend" {
      if i + 1 < args.length() {
        i = i + 1
        backend = args[i]
      } else {
        eprintln("[" + self.name + "] --backend needs a backend name; ignoring")
      }
    } else if a == "--frames" {
      if i + 1 < args.length() {
        i = i + 1
        match parse_nonneg_int(args[i]) {
          Some(n) => frames = n
          None =>
            eprintln(
              "[" + self.name + "] --frames " + args[i] + " is not a non-negative integer; ignoring",
            )
        }
      } else {
        eprintln("[" + self.name + "] --frames needs a count; ignoring")
      }
    }
    i = i + 1
  }
  { name: self.name, width, height, window, screenshot, backend, frames }
}

///|
/// Write `pixels` to the `--screenshot` path as a `DEFAULT_WIDTH`x
/// `DEFAULT_HEIGHT` PNG, as RGBA8 unless `bgra`.
///
/// Works identically on both native (writes PNG to filesystem via `tycho_io`)
/// and JS/browser (writes the exact same PNG bytes to
/// `globalThis.__tycho_io.files[path]`), so native and browser exports produce
/// bit-for-bit identically framed 800x600 PNGs.
pub fn Options::capture(
  self : Options,
  width : Int,
  height : Int,
  pixels : FixedArray[Byte],
  bgra? : Bool = false,
) -> Unit {
  if self.screenshot == "" {
    return
  }
  // Android is portrait and host-sized: capture the native frame instead of
  // letterboxing into the canonical 800x600 (see examples/ANDROID.md). The
  // NativeActivity bridge sets TYCHO_ANDROID=1; desktop and browser keep the
  // exact 800x600 contract. (An env flag keeps exwin free of the plat virtual
  // backend, which low-level example suites do not override.)
  let android = env_var("TYCHO_ANDROID") == "1"
  let (out_w, out_h, frame) = if android {
    let f = if bgra {
      swap_rb(width, height, pixels)
    } else {
      pixels
    }
    (width, height, f)
  } else {
    (DEFAULT_WIDTH, DEFAULT_HEIGHT, letterbox(width, height, pixels, bgra=bgra))
  }
  let ok = try {
    @image.save_png_rgba(
      self.screenshot,
      out_w,
      out_h,
      Bytes::from_array(frame),
    )
    true
  } catch {
    _ => false
  }
  let status = if ok { "ok" } else { "failed" }
  println("[" + self.name + "] screenshot=" + self.screenshot + " " + status)
}

///|
/// Copy `pixels` swapping the red and blue channels (BGRA8 -> RGBA8), keeping
/// the source size. Used by the Android native-size capture path.
fn swap_rb(
  width : Int,
  height : Int,
  pixels : FixedArray[Byte],
) -> FixedArray[Byte] {
  let n = width * height * 4
  let out = FixedArray::make(n, (0 : Byte))
  let lim = if pixels.length() < n { pixels.length() } else { n }
  let mut i = 0
  while i + 3 < lim {
    out[i] = pixels[i + 2]
    out[i + 1] = pixels[i + 1]
    out[i + 2] = pixels[i]
    out[i + 3] = pixels[i + 3]
    i = i + 4
  }
  out
}

///|
/// The size `width` x `height` occupies inside the canonical frame, aspect
/// preserved. `@exwin_2d` reuses the same math so the window preview and the
/// screenshot letterbox exactly the same way.
pub fn fit_size(width : Int, height : Int) -> (Int, Int) {
  fit_size_into(width, height, DEFAULT_WIDTH, DEFAULT_HEIGHT)
}

///|
/// The size `width` x `height` occupies inside a `box_w` x `box_h` frame,
/// aspect preserved and centred by the caller.
pub fn fit_size_into(
  width : Int,
  height : Int,
  box_w : Int,
  box_h : Int,
) -> (Int, Int) {
  if width <= 0 || height <= 0 || box_w <= 0 || box_h <= 0 {
    return (box_w, box_h)
  }
  let (dw, dh) = if width * box_h >= height * box_w {
    (box_w, height * box_w / width)
  } else {
    (width * box_h / height, box_h)
  }
  ((if dw < 1 { 1 } else { dw }), (if dh < 1 { 1 } else { dh }))
}

///|
/// Copy `pixels` into a `DEFAULT_WIDTH`x`DEFAULT_HEIGHT` RGBA8 frame, centred
/// with black bars, sampling nearest-neighbour so previews stay pixel-crisp.
fn letterbox(
  width : Int,
  height : Int,
  pixels : FixedArray[Byte],
  bgra? : Bool = false,
) -> FixedArray[Byte] {
  let cw = DEFAULT_WIDTH
  let ch = DEFAULT_HEIGHT
  let out = FixedArray::make(cw * ch * 4, (0 : Byte))
  if width <= 0 || height <= 0 || pixels.length() < width * height * 4 {
    return out
  }
  let (dw, dh) = fit_size(width, height)
  let off_x = (cw - dw) / 2
  let off_y = (ch - dh) / 2
  for y = 0; y < dh; y = y + 1 {
    let sy = y * height / dh
    for x = 0; x < dw; x = x + 1 {
      let sx = x * width / dw
      let si = (sy * width + sx) * 4
      let di = ((y + off_y) * cw + (x + off_x)) * 4
      let r = pixels[si].to_int()
      let b = pixels[si + 2].to_int()
      out[di] = (if bgra { b } else { r }).to_byte()
      out[di + 1] = pixels[si + 1]
      out[di + 2] = (if bgra { r } else { b }).to_byte()
      out[di + 3] = pixels[si + 3]
    }
  }
  out
}

// ---------------------------------------------------------------------------
// Shared pixel verification helpers (replaces per-example copy-paste)
// ---------------------------------------------------------------------------

///|
pub fn int_abs(v : Int) -> Int {
  if v < 0 { -v } else { v }
}

///|
pub fn pixel_rgb(px : FixedArray[Byte], w : Int, x : Int, y : Int) -> (Int, Int, Int) {
  let i = (y * w + x) * 4
  if i < 0 || i + 3 >= px.length() {
    return (-1, -1, -1)
  }
  (px[i].to_int(), px[i + 1].to_int(), px[i + 2].to_int())
}

///|
pub fn pixel_rgba(
  px : FixedArray[Byte],
  w : Int,
  x : Int,
  y : Int,
) -> (Int, Int, Int, Int) {
  let i = (y * w + x) * 4
  if i < 0 || i + 3 >= px.length() {
    return (-1, -1, -1, -1)
  }
  (px[i].to_int(), px[i + 1].to_int(), px[i + 2].to_int(), px[i + 3].to_int())
}

///|
pub fn close_to(
  actual : (Int, Int, Int),
  expected : (Int, Int, Int),
  tolerance : Int,
) -> Bool {
  let (ar, ag, ab) = actual
  let (er, eg, eb) = expected
  int_abs(ar - er) <= tolerance &&
  int_abs(ag - eg) <= tolerance &&
  int_abs(ab - eb) <= tolerance
}

///|
pub fn rgb_text(c : (Int, Int, Int)) -> String {
  let (r, g, b) = c
  "(\{r}, \{g}, \{b})"
}

///|
/// Number of pixels whose summed RGB channel difference exceeds `threshold`.
pub fn pixel_diff(
  a : FixedArray[Byte],
  b : FixedArray[Byte],
  threshold : Int,
) -> Int {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  let mut count = 0
  for i = 0; i + 3 < n; i = i + 4 {
    let sum = int_abs(a[i].to_int() - b[i].to_int()) +
      int_abs(a[i + 1].to_int() - b[i + 1].to_int()) +
      int_abs(a[i + 2].to_int() - b[i + 2].to_int())
    if sum > threshold {
      count = count + 1
    }
  }
  count
}

///|
/// Count pixels where at least one RGB channel is non-zero.
pub fn count_nonzero_rgb(pixels : FixedArray[Byte]) -> Int {
  let mut n = 0
  let mut i = 0
  while i + 3 < pixels.length() {
    if pixels[i] != (0 : Byte) ||
      pixels[i + 1] != (0 : Byte) ||
      pixels[i + 2] != (0 : Byte) {
      n = n + 1
    }
    i = i + 4
  }
  n
}

///|
fn luma(px : FixedArray[Byte], i : Int) -> Double {
  px[i].to_int().to_double() * 0.299 +
  px[i + 1].to_int().to_double() * 0.587 +
  px[i + 2].to_int().to_double() * 0.114
}

///|
/// 8x8 windowed luminance SSIM between two RGBA8 frames of size `w` x `h`.
pub fn windowed_ssim(
  a : FixedArray[Byte],
  b : FixedArray[Byte],
  w : Int,
  h : Int,
) -> Double {
  let c1 = 2.55 * 2.55
  let c2 = 7.65 * 7.65
  let ws = 8
  let n = (ws * ws).to_double()
  let mut total = 0.0
  let mut windows = 0
  let mut y0 = 0
  while y0 + ws <= h {
    let mut x0 = 0
    while x0 + ws <= w {
      let mut sx = 0.0
      let mut sy = 0.0
      let mut sxx = 0.0
      let mut syy = 0.0
      let mut sxy = 0.0
      for dy = 0; dy < ws; dy = dy + 1 {
        for dx = 0; dx < ws; dx = dx + 1 {
          let i = ((y0 + dy) * w + (x0 + dx)) * 4
          let lx = luma(a, i)
          let ly = luma(b, i)
          sx = sx + lx
          sy = sy + ly
          sxx = sxx + lx * lx
          syy = syy + ly * ly
          sxy = sxy + lx * ly
        }
      }
      let mux = sx / n
      let muy = sy / n
      let vx = sxx / n - mux * mux
      let vy = syy / n - muy * muy
      let cov = sxy / n - mux * muy
      let num = (2.0 * mux * muy + c1) * (2.0 * cov + c2)
      let den = (mux * mux + muy * muy + c1) * (vx + vy + c2)
      total = total + (if den > 0.0 { num / den } else { 1.0 })
      windows = windows + 1
      x0 = x0 + ws
    }
    y0 = y0 + ws
  }
  if windows == 0 { 1.0 } else { total / windows.to_double() }
}

///|
fn parse_size(s : String) -> (Int, Int)? {
  let mut width = 0
  let mut height = 0
  let mut in_height = false
  let mut digits = 0
  for c in s {
    let sep = c == 'x' || c == 'X' || c == '*'
    if sep {
      if in_height || digits == 0 {
        return None
      }
      in_height = true
      digits = 0
    } else {
      let d = c.to_int() - 48
      if d < 0 || d > 9 {
        return None
      }
      if in_height {
        height = height * 10 + d
      } else {
        width = width * 10 + d
      }
      digits = digits + 1
    }
  }
  if !in_height || digits == 0 || width <= 0 || height <= 0 {
    return None
  }
  Some((width, height))
}

///|
fn parse_nonneg_int(s : String) -> Int? {
  if s == "" {
    return None
  }
  let mut v = 0
  for c in s {
    let d = c.to_int() - 48
    if d < 0 || d > 9 {
      return None
    }
    v = v * 10 + d
  }
  Some(v)
}

///|
fn env_truthy(key : String) -> Bool {
  let v = env_var(key)
  v == "1" || v.equal_ignore_ascii_case("true") || v.equal_ignore_ascii_case("yes")
}

///|
fn env_var(key : String) -> String {
  platform_env_var(key)
}
