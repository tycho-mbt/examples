# android/frog-ferry

The [`general/frog-ferry`](../../general/frog-ferry) pond game running on Android.
The whole game (procedural pond, boat physics, spring frog tower, day cycle, HUD)
is the `general/frog-ferry` library; this entry calls its `run()` unchanged, so
there is a single source of truth.

## Android adaptations

- **Orientation — landscape.** The pond is a wide scene, so the packaged APK
  locks the activity to `sensorLandscape` (`run-example.py --apk` passes
  `--orientation sensorLandscape`; the system otherwise picks portrait on a
  portrait-native phone).
- **Resolution — device-native.** On-screen the swapchain follows the surface's
  current extent (e.g. 2400x1080 on a 2400x1080 display), not the 800x600
  headless target; the camera re-fits its aspect from `framebuffer_size()` every
  frame so the view is correct at any size.
- **Touch controls.** Desktop's pixel-scaled mouse drag (`dx / 70px`) saturates
  instantly on a high-DPI phone and the boat spins. `Input` now has a touch mode
  (enabled when `TYCHO_ANDROID=1`) with a normalised **dynamic virtual joystick**:
  <ul>
    <li>Press anywhere to anchor the stick; the drag vector is scaled by 24% of
        the screen's short side, so deflection is resolution-independent and a
        fingertip jitter can never slam the rudder to full lock. A 12% deadzone
        ignores micro-moves.</li>
    <li>Drag up = forward, down = reverse, left/right = turn. Rudder authority
        scales with throttle, so a stationary boat no longer pirouettes on a
        sideways drift.</li>
    <li><b>Tap</b> (press + release without dragging) starts a run / croaks.</li>
    <li>Two-finger pinch zooms (replaces the desktop wheel).</li>
    <li>An on-screen joystick ring + knob is drawn while you drag.</li>
  </ul>
  Desktop keyboard + mouse controls are unchanged.

## Run

```bash
# Headless self-verify on the device (prints the OK line, pulls a screenshot):
python3 tools/android/run-example.py android/frog-ferry

# Interactive, landscape APK:
python3 tools/android/run-example.py android/frog-ferry --apk
```

Headless expected output:

```text
[general/frog-ferry] OK — pond, water, boat, tower, HUD + pickup/delivery loop
```

## Screenshot

![android/frog-ferry screenshot](./screenshot.png)

> Live on-screen frame at the device's native landscape resolution (2400x1080),
> with the virtual joystick ring + knob visible mid-drag.
