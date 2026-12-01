# android/ssbo-probe

Minimal headless regression for **storage-buffer update visibility** on the
Android Vulkan path (SwiftShader) — the buffer kind 3D materials use. Same shape
as [`../ubo-probe`](../ubo-probe/README.md), but the fragment colour comes from
an SSBO bound with `bind_storage`: render, read back, update the buffer,
re-render into the same target, read back again — the two readbacks must differ.

Android-specific; see [`../../ANDROID.md`](../../ANDROID.md). The verified
frame is the intrinsic 64x64 canvas.

## Run

```bash
TYCHO_ANDROID_ABI=x86_64 bash tools/android/setup-toolchain.sh
PATH=$PWD/.toolchain-android:$PATH TYCHO_ANDROID_SO=0 \
  moon build --target native -g examples/android/ssbo-probe
adb push _build/native/debug/build/laplaceliu/tycho_examples/android/ssbo-probe/ssbo-probe.exe /data/local/tmp/ssbo
adb shell chmod 755 /data/local/tmp/ssbo
adb exec-out /data/local/tmp/ssbo
```

Expected:

```text
[android/ssbo-probe] OK — SSBO update visible: first=(255, 0, 0) second=(0, 255, 0)
```

## Screenshot

![android/ssbo-probe screenshot](./screenshot.png)

> The captured frame is the second render (green). Set `TYCHO_SCREENSHOT=<path>`
> to write it.