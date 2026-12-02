// Unified input layer — ported from the reference `src/core/Input.ts`.
//
// Desktop: WASD / arrow keys + Space to croak; press-and-drag with the mouse to
// steer relative to the press point (scaled in pixels for an 800x600 window).
//
// Touch (Android/iOS): a normalised dynamic joystick. A finger press anchors the
// stick at the touch point and the drag vector is scaled by a fraction of the
// screen's short side, so control is resolution-independent and a fingertip
// jitter near the anchor can never slam the rudder to full lock (the old
// `dx / 70px` mapping saturated instantly on a 2400px phone and the boat spun).
// A tap (press + release without moving) croaks / starts a run; two fingers
// pinch to zoom.

///|
pub struct Input {
  mut enabled : Bool
  mut up : Bool
  mut down : Bool
  mut left : Bool
  mut right : Bool
  mut croak : Bool
  mut pointer_active : Bool
  mut origin_x : Float
  mut origin_y : Float
  mut curr_x : Float
  mut curr_y : Float
  mut wheel : Float
  // --- touch joystick ---
  mut touch_mode : Bool
  mut radius : Float // full-deflection drag distance in pixels
  mut primary_id : Int
  mut secondary_id : Int
  mut moved : Bool // did the primary finger move beyond the tap slop?
  mut sec_x : Float
  mut sec_y : Float
  mut pinch_dist : Float
}

///|
pub fn Input::new() -> Input {
  {
    enabled: true,
    up: false,
    down: false,
    left: false,
    right: false,
    croak: false,
    pointer_active: false,
    origin_x: (0.0 : Float),
    origin_y: (0.0 : Float),
    curr_x: (0.0 : Float),
    curr_y: (0.0 : Float),
    wheel: (0.0 : Float),
    touch_mode: false,
    radius: (200.0 : Float),
    primary_id: -1,
    secondary_id: -1,
    moved: false,
    sec_x: (0.0 : Float),
    sec_y: (0.0 : Float),
    pinch_dist: (0.0 : Float),
  }
}

///|
pub fn Input::is_touch(self : Input) -> Bool {
  self.touch_mode
}

///|
pub fn Input::enable_touch(self : Input) -> Unit {
  self.touch_mode = true
}

///|
/// Track the frame size so the joystick's full-deflection radius stays a
/// resolution-independent fraction of the short side.
pub fn Input::set_viewport(self : Input, w : Int, h : Int) -> Unit {
  let short = if w < h { w } else { h }
  if short > 0 {
    self.radius = fi(short) * (0.24 : Float)
  }
}

///|
pub fn Input::clear(self : Input) -> Unit {
  self.up = false
  self.down = false
  self.left = false
  self.right = false
  self.croak = false
  self.pointer_active = false
  self.wheel = (0.0 : Float)
  self.primary_id = -1
  self.secondary_id = -1
  self.moved = false
  self.pinch_dist = (0.0 : Float)
}

///|
fn set_key(self : Input, key : @plat.KeyCode, down : Bool) -> Unit {
  match key {
    @plat.KeyCode::W | @plat.KeyCode::Up => self.up = down
    @plat.KeyCode::S | @plat.KeyCode::Down => self.down = down
    @plat.KeyCode::A | @plat.KeyCode::Left => self.left = down
    @plat.KeyCode::D | @plat.KeyCode::Right => self.right = down
    @plat.KeyCode::Space =>
      if down {
        self.croak = true
      }
    _ => ()
  }
}

///|
pub fn Input::handle(self : Input, event : @plat.Event) -> Unit {
  if self.touch_mode {
    // The Android bridge mirrors the primary touch as compatible mouse events;
    // in touch mode we drive everything from the native Touch events instead so
    // the two paths do not double-handle the same finger.
    match event {
      @plat.Event::TouchDown(id, x, y) => self.touch_down(id, fi(x), fi(y))
      @plat.Event::TouchMove(id, x, y) => self.touch_move(id, fi(x), fi(y))
      @plat.Event::TouchUp(id, _x, _y) => self.touch_up(id)
      _ => ()
    }
  } else {
    match event {
      @plat.Event::KeyDown(key, _) => self.set_key(key, true)
      @plat.Event::KeyUp(key, _) => self.set_key(key, false)
      @plat.Event::MouseDown(@plat.MouseButton::Left, x, y) =>
        if self.enabled && !self.pointer_active {
          self.pointer_active = true
          self.origin_x = fi(x)
          self.origin_y = fi(y)
          self.curr_x = self.origin_x
          self.curr_y = self.origin_y
        }
      @plat.Event::MouseMove(x, y) =>
        if self.pointer_active {
          self.curr_x = fi(x)
          self.curr_y = fi(y)
        }
      @plat.Event::MouseUp(@plat.MouseButton::Left, _, _) =>
        self.pointer_active = false
      @plat.Event::MouseScroll(_, dy) =>
        if self.enabled {
          self.wheel = self.wheel + fi(dy)
        }
      _ => ()
    }
  }
}

fn touch_down(self : Input, id : Int, x : Float, y : Float) -> Unit {
  if !self.enabled {
    return
  }
  if !self.pointer_active {
    self.pointer_active = true
    self.primary_id = id
    self.origin_x = x
    self.origin_y = y
    self.curr_x = x
    self.curr_y = y
    self.moved = false
  } else if self.secondary_id < 0 {
    self.secondary_id = id
    self.sec_x = x
    self.sec_y = y
    let dx = self.sec_x - self.curr_x
    let dy = self.sec_y - self.curr_y
    self.pinch_dist = @tmath.sqrt(dx * dx + dy * dy)
  }
}

fn touch_move(self : Input, id : Int, x : Float, y : Float) -> Unit {
  if id == self.primary_id {
    self.curr_x = x
    self.curr_y = y
    let dx = self.curr_x - self.origin_x
    let dy = self.curr_y - self.origin_y
    // A few pixels of slop so a tap reads as a tap, not a tiny drag.
    if @tmath.sqrt(dx * dx + dy * dy) > (14.0 : Float) {
      self.moved = true
    }
  } else if id == self.secondary_id {
    self.sec_x = x
    self.sec_y = y
    let dx = self.sec_x - self.curr_x
    let dy = self.sec_y - self.curr_y
    let d = @tmath.sqrt(dx * dx + dy * dy)
    if self.pinch_dist > (1.0 : Float) {
      // Spreading the fingers zooms in (positive wheel), pinching zooms out.
      self.wheel = self.wheel + (d - self.pinch_dist) * (0.05 : Float)
    }
    self.pinch_dist = d
  }
}

fn touch_up(self : Input, id : Int) -> Unit {
  if id == self.primary_id {
    // A tap (no meaningful drag) is a croak / start request.
    if !self.moved {
      self.croak = true
    }
    self.pointer_active = false
    self.primary_id = -1
    // If a second finger is still down, promote it so steering continues.
    if self.secondary_id >= 0 {
      self.primary_id = self.secondary_id
      self.secondary_id = -1
      self.origin_x = self.sec_x
      self.origin_y = self.sec_y
      self.curr_x = self.origin_x
      self.curr_y = self.origin_y
      self.pointer_active = true
      self.moved = true
      self.pinch_dist = (0.0 : Float)
    }
  } else if id == self.secondary_id {
    self.secondary_id = -1
    self.pinch_dist = (0.0 : Float)
  }
}

///|
/// Returns `(throttle, steer)` in [-1, 1]. `steer > 0` turns left.
pub fn Input::sample(self : Input) -> (Float, Float) {
  if !self.enabled {
    return ((0.0 : Float), (0.0 : Float))
  }
  let mut throttle = (0.0 : Float)
  let mut steer = (0.0 : Float)
  if self.up {
    throttle = throttle + (1.0 : Float)
  }
  if self.down {
    throttle = throttle - (1.0 : Float)
  }
  if self.left {
    steer = steer + (1.0 : Float)
  }
  if self.right {
    steer = steer - (1.0 : Float)
  }
  if throttle != (0.0 : Float) || steer != (0.0 : Float) {
    return (throttle, steer)
  }
  if self.pointer_active {
    // Drag up = forward, drag right = turn right, scaled by the drag length.
    let dx = self.curr_x - self.origin_x
    let dy = self.curr_y - self.origin_y
    let dist = @tmath.sqrt(dx * dx + dy * dy)
    if dist > (6.0 : Float) {
      let strength = @tmath.min_f((1.0 : Float), (dist - (6.0 : Float)) / (60.0 : Float))
      let steer_raw = @tmath.clamp_f(dx / (70.0 : Float), -(1.0 : Float), (1.0 : Float))
      let align = (0.35 : Float) + (0.65 : Float) * @tmath.max_f((0.0 : Float), -dy / dist)
      return (strength * align, steer_raw)
    }
  }
  ((0.0 : Float), (0.0 : Float))
}

///|
/// Screen-space joystick direction `(nx, ny, magnitude)` while a touch drag is
/// active: `nx` is right-positive, `ny` is down-positive, both in [-1, 1], and
/// `magnitude` in [0, 1]. `None` when idle or inside the deadzone.
///
/// The caller turns this into a desired world heading: the diorama camera has a
/// fixed yaw (looking down -Z), so screen-right is world +X and screen-up is
/// world -Z.
pub fn Input::touch_dir(self : Input) -> (Float, Float, Float)? {
  if !self.touch_mode || !self.pointer_active {
    return None
  }
  let dx = self.curr_x - self.origin_x
  let dy = self.curr_y - self.origin_y
  let dist = @tmath.sqrt(dx * dx + dy * dy)
  let dead = self.radius * (0.12 : Float)
  if dist < dead {
    return None
  }
  let nx = @tmath.clamp_f(dx / self.radius, -(1.0 : Float), (1.0 : Float))
  let ny = @tmath.clamp_f(dy / self.radius, -(1.0 : Float), (1.0 : Float))
  let mag = @tmath.min_f((1.0 : Float), dist / self.radius)
  Some((nx, ny, mag))
}

///|
/// Direction-style touch drive: the stick points where the boat should go (in
/// camera space, like a mobile MOBA — "push the way you want to row"), so the
/// boat turns its bow toward the stick and then moves. `heading` is the boat's
/// current heading (`forward = (-sin h, -cos h)`). Returns `(throttle, steer)`.
pub fn Input::touch_drive(self : Input, heading : Float) -> (Float, Float) {
  match self.touch_dir() {
    None => ((0.0 : Float), (0.0 : Float))
    Some((nx, ny, mag)) => {
      // Screen direction (right = +X, down = +Z) -> desired world heading.
      let target = @tmath.atan2(-nx, -ny)
      let mut err = target - heading
      while err > PI_F {
        err = err - 2.0 * PI_F
      }
      while err < -PI_F {
        err = err + 2.0 * PI_F
      }
      // Steer proportional to the heading error (full rudder past ~50°).
      let steer = @tmath.clamp_f(err / (0.9 : Float), -(1.0 : Float), (1.0 : Float))
      // Throttle follows alignment: little forward drive while facing away, and
      // a gentle reverse for an about-face rather than a pirouette in place.
      let align = @tmath.cos(err)
      let throttle = mag * (if align >= (0.0 : Float) {
        align
      } else {
        align * (0.45 : Float)
      })
      (throttle, steer)
    }
  }
}

///|
/// Joystick visual `(origin_x, origin_y, knob_x, knob_y, radius)` while a touch
/// drag is active; `None` on desktop or when idle.
pub fn Input::joystick(self : Input) -> (Float, Float, Float, Float, Float)? {
  if !self.touch_mode || !self.pointer_active {
    return None
  }
  let dx = self.curr_x - self.origin_x
  let dy = self.curr_y - self.origin_y
  let dist = @tmath.sqrt(dx * dx + dy * dy)
  let r = self.radius
  let (kx, ky) = if dist > r && dist > (0.0 : Float) {
    (self.origin_x + dx / dist * r, self.origin_y + dy / dist * r)
  } else {
    (self.curr_x, self.curr_y)
  }
  Some((self.origin_x, self.origin_y, kx, ky, r))
}

///|
/// Drains the wheel delta accumulated since the last call.
pub fn Input::take_wheel(self : Input) -> Float {
  let w = self.wheel
  self.wheel = (0.0 : Float)
  w
}

///|
/// Drains the jump/croak request.
pub fn Input::take_croak(self : Input) -> Bool {
  let c = self.croak
  self.croak = false
  c
}
