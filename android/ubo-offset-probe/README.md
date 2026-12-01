# android/ubo-offset-probe

Minimal headless regression for **high-offset uniform field reads** on the
Android Vulkan path (SwiftShader). The 3D `FrameUBO` is 272 bytes and fog lives
at offset 240; this probe uses a 272-byte UBO whose colour field sits at offset
240 (15 `vec4` of padding before it), exactly like `fogColor`. Render, read back,
update the field at 240, re-render, read back — the two readbacks must differ.

Android-specific; see [`../../ANDROID.md`](../../ANDROID.md). The verified
frame is the intrinsic 64x64 canvas.

## Run

```bash
TYCHO_ANDROID_ABI=x86_64 bash tools/android/setup-toolchain.sh
PATH=$PWD/.toolchain-android:$PATH TYCHO_ANDROID_SO=0 \
  moon build --target native -g examples/android/ubo-offset-probe
adb push _build/native/debug/build/laplaceliu/tycho_examples/android/ubo-offset-probe/ubo-offset-probe.exe /data/local/tmp/ofs
adb shell chmod 755 /data/local/tmp/ofs
adb exec-out /data/local/tmp/ofs
```

Expected:

```text
[android/ubo-offset-probe] OK — offset-240 field visible: first=(255, 0, 0) second=(0, 255, 0)
```

## Screenshot

![android/ubo-offset-probe screenshot](./screenshot.png)

> The captured frame is the second render (green). Set `TYCHO_SCREENSHOT=<path>`
> to write it.