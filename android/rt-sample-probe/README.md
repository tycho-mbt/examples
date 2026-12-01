# android/rt-sample-probe

Minimal headless regression for **sampling a just-rendered texture** on the
Android Vulkan path (SwiftShader) — the shape of the 3D renderer's
`hdr -> tonemap -> output` chain. Render a colour into texture A (an RGBA16F
render target), then sample A in a second pass that writes texture B, both
recorded into ONE command buffer; read B back. Update the colour, re-render A,
re-sample into B, read B again — the two readbacks must differ.

Android-specific; see [`../../ANDROID.md`](../../ANDROID.md). The verified
frame is the intrinsic 64x64 canvas.

## Run

```bash
TYCHO_ANDROID_ABI=x86_64 bash tools/android/setup-toolchain.sh
PATH=$PWD/.toolchain-android:$PATH TYCHO_ANDROID_SO=0 \
  moon build --target native -g examples/android/rt-sample-probe
adb push _build/native/debug/build/laplaceliu/tycho_examples/android/rt-sample-probe/rt-sample-probe.exe /data/local/tmp/rts
adb shell chmod 755 /data/local/tmp/rts
adb exec-out /data/local/tmp/rts
```

Expected:

```text
[android/rt-sample-probe] OK — re-rendered source visible: first=(255, 0, 0) second=(0, 255, 0)
```

## Screenshot

![android/rt-sample-probe screenshot](./screenshot.png)

> The captured frame is the second sample (green). Set `TYCHO_SCREENSHOT=<path>`
> to write it.