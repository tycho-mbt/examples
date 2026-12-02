# android/depth-sample-probe

Minimal headless regression for **sampling a just-written depth buffer** on the
Android Vulkan path — the shape of the 3D renderer's SSAO / TAA passes. Render a
fullscreen triangle that writes a known depth (`gl_Position.z = 0.5` → window
depth 0.5) into a `Depth32F` attachment with `store_op = Store`, transition it
for sampling, then sample it in a second pass of the same command buffer and
output the depth as grayscale. The centre texel must read back ~128.

This regresses the bug where the forward pass cleared depth with `store_op =
DontCare` unless a transmission batch was present: SSAO/TAA read depth back as a
texture, so a driver that honours `DontCare` by discarding (Adreno/tilers) made
them sample an empty buffer. See [`../../ANDROID.md`](../../ANDROID.md).

Android-specific; the verified frame is the intrinsic 64x64 canvas.

## Run

```bash
# arm64-v8a (default) for a real device; TYCHO_ANDROID_ABI=x86_64 for the emulator
bash tools/android/setup-toolchain.sh
PATH=$PWD/.toolchain-android:$PATH TYCHO_ANDROID_SO=0 \
  moon build --target native -g examples/android/depth-sample-probe
adb push _build/native/debug/build/laplaceliu/tycho_examples/android/depth-sample-probe/depth-sample-probe.exe /data/local/tmp/dsp
adb shell chmod 755 /data/local/tmp/dsp
adb exec-out /data/local/tmp/dsp
```

Expected:

```text
[android/depth-sample-probe] OK — depth sample reads back: centre=(128,128,128)
```

## Screenshot

![android/depth-sample-probe screenshot](./screenshot.png)

> The captured frame is the sampled depth (mid-grey = 0.5). Set
> `TYCHO_SCREENSHOT=<path>` to write it.
