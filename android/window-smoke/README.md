# android/window-smoke

On-device **on-screen** smoke test for the Android Vulkan path. Packaged as a
NativeActivity APK, it opens the host `ANativeWindow`, adopts its (portrait)
size, renders a fullscreen triangle through the swapchain and reads back the
centre texel to assert presentation. It also exercises touch (a swipe changes
the colour) and the HOME/resume lifecycle.

Android-specific; see [`../../ANDROID.md`](../../ANDROID.md). The screenshot is
the native host frame (e.g. 1080x2424), not the desktop 800x600 contract.

## Run

```bash
python3 tools/android/run-device-suite.py   # L3 packages, installs, launches
```

Expected (in the app stdout / device-suite log):

```text
onscreen centre texel: r=64 g=128 b=191 pixel_check=true
[android/window-smoke] OK — rendered N frames on screen (0 validation errors)
```

## Screenshot

![android/window-smoke screenshot](./screenshot.png)

> The bridge defaults `TYCHO_SCREENSHOT` to the app's internal storage; the
> device suite pulls it via `run-as … cat files/screenshot.png`.