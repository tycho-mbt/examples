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
- **Input.** The bridge maps the primary touch to compatible mouse events, so a
  tap starts/restarts a run (the desktop click path). Dragging rows the boat.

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

> Live on-screen frame at the device's native landscape resolution (2400x1080).
