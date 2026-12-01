# android/headless-smoke

On-device **headless** smoke test for the Android Vulkan path. Creates a
headless device, clears one offscreen target and draws a fullscreen triangle
into another, reads both back and asserts the pixels. It runs identically as an
adb-pushed executable and inside the NativeActivity APK, and prints one
`OK`/`FAIL` line.

Android-specific; see [`../../ANDROID.md`](../../ANDROID.md). The verified
frame is the intrinsic 64x64 canvas (Android examples are not bound by the
desktop 800x600 contract).

## Run

```bash
python3 tools/android/run-device-suite.py   # L2 headless + L3 on-screen
```

Expected:

```text
[android/headless-smoke] OK — offscreen clear+triangle (64x64, 0 validation errors)
```

## Screenshot

![android/headless-smoke screenshot](./screenshot.png)

> Set `TYCHO_SCREENSHOT=<path>` to capture the triangle target as a PNG.