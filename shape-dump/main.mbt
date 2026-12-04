// Shape dump for HarfBuzz comparison.
// Usage: shape-dump <font.ttf> <text>   (size fixed at 48px for now)

///|
fn parse_uint(s : String) -> Int {
  let mut v = 0
  for c in s {
    let d = c.to_int()
    if d >= 48 && d <= 57 {
      v = v * 10 + (d - 48)
    }
  }
  v
}

///|
// Parse a "tag=value,tag=value" feature spec into FontFeature toggles.
fn parse_features(s : String) -> Array[@t2d.FontFeature] {
  let out : Array[@t2d.FontFeature] = []
  let mut tag = ""
  let mut val = ""
  let mut in_val = false
  for ch in s {
    if ch == ',' {
      if tag.length() > 0 {
        let v = if in_val && val.length() > 0 { parse_uint(val) } else { 1 }
        out.push(@t2d.FontFeature::new(tag, value=v))
      }
      tag = ""
      val = ""
      in_val = false
    } else if ch == '=' {
      in_val = true
    } else if in_val {
      val = val + ch.to_string()
    } else {
      tag = tag + ch.to_string()
    }
  }
  if tag.length() > 0 {
    let v = if in_val && val.length() > 0 { parse_uint(val) } else { 1 }
    out.push(@t2d.FontFeature::new(tag, value=v))
  }
  out
}

///|
fn main {
  let args = @env.args()
  if args.length() < 3 {
    println("usage: shape-dump <font.ttf> <text> [size_px] [wght] [features]")
    return
  }
  let font_path = args[1]
  let text = args[2]
  let size = if args.length() >= 4 {
    Float::from_int(parse_uint(args[3]))
  } else {
    (48.0 : Float)
  }
  let bytes = @image.read_file_bytes(font_path)
  let font = match @t2d.FontFace::from_ttf_bytes(bytes) {
    Some(f) => f
    None => {
      println("{\"error\":\"failed to parse font\"}")
      return
    }
  }
  // Optional 5th argument: wght axis value (variable fonts).
  if args.length() >= 5 && args[4].length() > 0 {
    font.set_variation("wght", Float::from_int(parse_uint(args[4])))
  }
  // Optional 6th argument: OpenType feature toggles ("smcp=1,tnum=1").
  let features = if args.length() >= 6 {
    parse_features(args[5])
  } else {
    []
  }
  let para = @t2d.ParagraphBuilder::new()
    .add_text(
      text,
      style=@t2d.TextStyle::new(font=font, font_size=size, features=features),
    )
    .build()
  para.layout((1.0e9 : Float))
  let glyphs : Array[String] = []
  for g in para.placed_glyphs() {
    glyphs.push(
      "{\"gid\":\{g.glyph_id},\"cp\":\{g.codepoint},\"cluster\":\{g.char_index},\"advance\":\{g.advance},\"x\":\{g.x},\"y\":\{g.baseline_y}}",
    )
  }
  println(
    "{\"font\":\"\{font_path}\",\"text\":\"\{text}\",\"size\":\{size},\"glyphs\":[\{glyphs.join(",")}]}",
  )
}
