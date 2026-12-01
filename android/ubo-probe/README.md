# android/ubo-probe

Minimal headless regression for **uniform-buffer update visibility** on the
Android Vulkan path (SwiftShader). Renders a fullscreen triangle whose fragment
colour comes from a UBO, reads it back, updates the *same* buffer to a new
colour, re-renders into the *same* target and reads back again — the two
readbacks must differ. This isolates the offscreen render / buffer-update /
readback path from any 3D-layer involvement.

Android-specific; see [`../../ANDROID.md`](../../ANDROID.md). The verified
frame is the intrinsic 64x64 canvas.

## Run

```bash
TYCHO_ANDROID_ABI=x86_64 bash tools/android/setup-toolchain.sh
PATH=$PWD/.toolchain-android:$PATH TYCHO_ANDROID_SO=0 \
  moon build --target native -g examples/android/ubo-probe
adb push _build/native/debug/build/laplaceliu/tycho_examples/android/ubo-probe/ubo-probe.exe /data/local/tmp/ubo
adb shell chmod 755 /data/local/tmp/ubo
adb exec-out /data/local/tmp/ubo
```

Expected:

```text
[android/ubo-probe] OK — UBO update visible: first=(255, 0, 0) second=(0, 255, 0)
```

## Screenshot

![android/ubo-probe screenshot](./screenshot.png)

> The captured frame is the second render (green). Set `TYCHO_SCREENSHOT=<path>`
> to write it.