# Running the Tycho examples on Android

The cross-target scene examples (`rhi/*`, `2d/*`, `3d/*`, `ui/*`, `general/*`,
`geometry/*`, `nurbs/*`) run on Android through the same `native + Vulkan`
backend cell as desktop. This document describes the adaptation; the backend
itself is designed in the workspace `docs/android-design.md`.

## Entry points

Every cross-target example already splits into a target-agnostic `scene.mbt`
(`pub async fn run()`) plus thin `native/` and `js/` executables. Android adds a
third thin executable, `android/`, that is byte-for-byte the native entry:

```moonbit
// examples/<cat>/<name>/android/main.mbt
async fn main { @scene.run() }
```

```moonbit
// examples/<cat>/<name>/android/moon.pkg
import { "laplaceliu/tycho_examples/<cat>/<name>" @scene }
pkgtype(kind: "executable")
supported_targets = "native"
options(overrides: [
  "laplaceliu/tycho/rhi/backend/native",
  "laplaceliu/tycho/plat/backend/native",
])
```

No scene code changes. `tools/android/add-android-entries.py` generates these
packages for every example that has both `scene.mbt` and `native/`.

## Two run modes

| Mode | How | What happens |
|---|---|---|
| **Headless (adb)** | cross-build `android/` to an ELF executable, `adb push` + run | `android_main` is *not* involved, no `TYCHO_WINDOW` is set, so `Options::parse` stays headless: the scene renders offscreen, asserts pixels and prints `OK`/`FAIL`. Scales to the whole suite without APKs. |
| **On-screen (APK)** | cross-build `android/` with `TYCHO_ANDROID_SO=1`, package as a NativeActivity APK | `android_main` sets `TYCHO_WINDOW=1` and a frame budget before calling MoonBit `main`, so the scene opens the host surface and renders interactively, then self-terminates. |

The split is automatic: the env defaults live in `android_main` (only present in
the `.so`), never in the adb executable.

## Portrait size policy (800x600 relaxed)

Android phones are portrait, so the canonical 800x600 frame does **not** apply
on Android:

- **On-screen** rendering uses the host `ANativeWindow` size (e.g. 1080x2424).
  The Vulkan swapchain already adopts `currentExtent`; `exwin_2d.fit` letterboxes
  a fixed 2D canvas into that portrait frame; 3D cameras read the live swapchain
  aspect. No scene change is needed.
- **Screenshots** on Android are saved at the *native frame size* instead of
  being letterboxed into 800x600. The NativeActivity bridge sets `TYCHO_ANDROID=1`
  and `exwin.Options::capture` branches on that flag (an env flag keeps `exwin`
  free of the `plat` virtual backend, which the low-level example suites do not
  override). Desktop and browser exports keep the exact 800x600 contract.
- **Offscreen verification** keeps each scene's intrinsic verification size, so
  pixel assertions stay target-independent.

The root `README.md` notes this exception.

## Touch input

Scenes drive cameras and gestures with mouse events (`OrbitCamera::apply`,
`FlyCamera::apply`, UI gesture arenas). On Android the window backend maps the
**primary touch pointer** to compatible mouse events *in addition to* the native
`TouchDown/Move/Up`:

| Touch | Also emitted |
|---|---|
| `ACTION_DOWN` / `POINTER_DOWN` (id 0) | `MouseDown(Left, x, y)` |
| `ACTION_MOVE` (id 0) | `MouseMove(x, y)` |
| `ACTION_UP` / `POINTER_UP` / `CANCEL` (id 0) | `MouseUp(Left, x, y)` |

So a one-finger drag orbits/flies the camera with zero scene changes. Secondary
pointers stay touch-only. Pinch-to-zoom is not synthesized yet (no `MouseScroll`
equivalent); orbit rotation works, zoom is a follow-up.

## Assets & fonts

Asset-dependent scenes (`3d/iridescence-lamp`, `3d/gltf-viewer`, …) read
`examples/assets/...` through `tycho_io`, which resolves a relative path by
walking up from the executable directory. `run-example.py` therefore pushes the
`examples/assets` tree to `/data/local/tmp/examples/assets` (next to the pushed
binaries) so the relative paths resolve on-device.

Font-dependent scenes (`2d/emoji`, `2d/i18n-text`, `2d/msdf`) discover faces via
`TYCHO_FONT_DIR` with the canonical Linux names. The runner pushes
`DejaVuSans.ttf`, `NotoColorEmoji.ttf` and `DroidSansFallbackFull.ttf` from the
host into `/data/local/tmp/fonts` and sets `TYCHO_FONT_DIR` accordingly. With
these in place the three font scenes pass headlessly.

## Screenshots

Every Android run can emit a PNG:

- The bridge (`android_main`) defaults `TYCHO_SCREENSHOT` to
  `<internalDataPath>/screenshot.png`, so APK scenes capture automatically; the
  runner pulls it via `run-as … cat files/screenshot.png`.
- Headless runs set `TYCHO_SCREENSHOT=/data/local/tmp/tycho-<slug>.png` and pull
  it with `adb pull`.
- The two smoke scenes honour `TYCHO_SCREENSHOT` directly (offscreen target /
  swapchain readback → `tycho_image.save_png_rgba`).

Screenshots land in `_build/screenshots/`. On Android they are saved at the
native frame size (portrait), e.g. `ui_touch_controls.png` 420x760,
`android-window-smoke.png` 1080x2424.

## UI example

`ui/touch-controls` is a portrait, touch-first control panel (tap counter with
large +/- targets, brightness slider, haptics switch, colour chips). It is
verified headlessly with `WidgetTester.tap` — the same pointer path a finger
uses — plus pixel assertions, and runs live through `AppRunner` with `--window`.
It passes on desktop Lavapipe and on the Android emulator and produces a
portrait screenshot.

## Packaging & verification

- `tools/android/package-apk.py --package io.tycho.<slug> --label <name>` builds
  a per-example APK (the `.so` soname stays `tycho_app`).
- `tools/android/run-example.py <cat>/<name>` cross-builds the `android/` target,
  pushes assets/fonts, runs it headless over adb, asserts the `OK` line and
  pulls a screenshot; `--apk` instead packages, installs and launches the
  on-screen APK.
- `tools/android/run-device-suite.py` keeps the two smoke scenes (with
  screenshots) and can iterate a representative scene list.
- `examples/android/{ubo,ssbo,rt-sample,ubo-offset}-probe` are minimal headless
  regressions that bisect the 3D rendering path. Each renders, reads back,
  updates state, re-renders and reads back again — the two readbacks must
  differ. All pass on SwiftShader (see the 3D diagnosis below).
- `examples/android/depth-sample-probe` renders a known depth (`gl_Position.z
  = 0.5` -> depth 0.5), transitions the depth attachment for sampling, then
  samples it in a second pass and reads the value back (~128). It regresses the
  depth-as-sample-texture path used by SSAO/TAA.

## M3 features

- **Vulkan 1.1/1.2 fallback.** The instance requests 1.3 but clamps to a genuine
  1.1/1.2 loader (`vkEnumerateInstanceVersion`); on such devices
  `dynamicRendering` + `synchronization2` are enabled through
  `VK_KHR_dynamic_rendering` / `VK_KHR_synchronization2` (extension feature
  structs in the `pNext` chain), and the dispatch resolves 1.3-promoted entry
  points via their `KHR` aliases when the core name is absent. 1.2-only features
  (indirect count, descriptor indexing) are gated off on 1.1. Validated by forcing
  the extension path on Lavapipe (`rhi/triangle`, `3d/hello` OK).
- **AChoreographer frame pacing.** Opt-in via `TYCHO_ANDROID_CHOREOGRAPHER=1`. A
  dedicated thread runs its own `ALooper` + `AChoreographer` frame callback and
  publishes the vsync timestamp/period; `plat.wait_frame()` (called from
  `app.next_frame`) sleeps to the next refresh boundary. Default off — FIFO
  present already vsync-locks. Verified on the emulator (clock starts, renders).
- **Pre-rotation.** When the surface's supported transforms lack identity and the
  current transform is 90°/270°, the swapchain swaps its extent and presents with
  that `preTransform`, so the compositor skips a rotation blit. The emulator
  reports identity, so this path is exercised only on rotated real devices — and
  now is: a landscape (`sensorLandscape`) run on the Xiaomi 13 Ultra creates a
  2400x1080 swapchain and passes L2+L3 (`pixel_check=true`, touch, lifecycle) in
  landscape, matching portrait. Getting there surfaced a real bug: present's
  `VK_SUBOPTIMAL_KHR` was raised as a fatal error (see the fixes note below).
- **x86_64 emulator.** `TYCHO_ANDROID_ABI=x86_64` builds for the API-36 emulator
  image (shipping artifacts remain arm64-v8a).

### GameActivity (androidx.games) — partial

An alternative to the zero-Java NativeActivity host. The native side is built
with `TYCHO_ANDROID_GAMEACTIVITY=1`: `window_android.c` switches to the
GameActivity glue (input arrives as buffered motion/key arrays, translated to the
same plat events), `cc-wrap.py` links `libgame-activity_static.a` +
`libc++_shared`. Packaging needs a small Java launcher, so:

```bash
bash tools/android/gameactivity/setup-gameactivity.sh   # aar + androidx deps
TYCHO_ANDROID_GAMEACTIVITY=1 TYCHO_ANDROID_SO=1 moon build --target native -g <example>/android
python3 tools/android/package-gameactivity-apk.py <so>  # javac + d8 + aapt2
```

Status: the APK installs/launches and the swapchain readback is correct
(`pixel_check=true`). **On-screen SurfaceView compositing is not yet stable**
(white screen; a translucent theme + `setZOrderOnTop` shows it only intermittently)
— the GameActivity surface lifecycle / Vulkan present hookup needs more work.
Soft keyboard (GameTextInput) and Swappy frame pacing are not wired yet.
NativeActivity remains the default on-screen host. Switching between the two
modes requires a clean `_build/native` (the C glue differs), like an ABI switch.

## Scope

Adapted: every example with `scene.mbt` + `native/` (54 scenes, incl.
`ui/touch-controls`), plus `android/frog-ferry` — the `general/frog-ferry` pond
game, refactored into a `library` with a thin Android entry that runs it
landscape at the device resolution. Excluded: desktop-only low-level suites
(`dx12/*`, `vulkan/*`, `window/*`, `shape-dump`). Scenes that require
mobile-unavailable features (mesh shaders, ray query, bindless, indirect-count)
gate on `DeviceCapabilities` and report `SKIP`/`FAIL` rather than crashing; the
verified subset is listed by the device suite.

## Verification (API-36 emulator, SwiftShader Vulkan 1.3)

- **Headless sweep:** with assets/fonts pushed, the font scenes
  (`2d/emoji`, `2d/i18n-text`, `2d/msdf`) and the new `ui/touch-controls` pass,
  bringing the passing set to ~37 / 54. The remaining failures are advanced 3D
  pixel-difference passes (MSAA, SSAO, TAA, point/shadow atlases, iridescence,
  clearcoat, HDR-IBL, animation, fog/sheen variants). They render cleanly (0
  validation errors) and pass on desktop Lavapipe.
- **RHI is sound:** the probes all pass on SwiftShader, so the 3D failures
  are *not* a generic offscreen / buffer-update / readback bug (see the diagnosis
  below).
- **On-screen APK:** `3d/showcase` renders portrait (1080x2424); a one-finger
  drag orbits the camera (≈2.6M pixels change) via the primary-touch→mouse
  compatibility, with zero scene changes.
- **Smoke suite:** `run-device-suite.py` L2+L3 `ALL PASS`, with screenshots.

## Verification (real device: Xiaomi 13 Ultra, arm64-v8a, Adreno, Android 16)

- **Headless sweep: 54 / 54 PASS** (arm64-v8a build, real Qualcomm Adreno
  Vulkan driver). The ~17 scenes that fail on SwiftShader all pass here, which
  confirms the diagnosis below.
- **Fog/sheen (the canonical case):** `3d/hello` reports `fog_diff=274158
  sheen_diff=16359` on Adreno (vs `0` on SwiftShader) — the buffer updates and
  PBR lobe execution are correct on real hardware.
- **Probes:** `ubo-probe`, `ssbo-probe`, `rt-sample-probe`, `ubo-offset-probe`
  and `depth-sample-probe` all pass on Adreno.
- **Capability gating:** `3d/gpu-driven` (compute culling + indirect draw),
  `3d/instances` (bindless/instancing) and `3d/batch-lod-bvh` pass;
  `3d/ray-shadow` reports `rt_supported=false` and skips cleanly (this Adreno
  driver exposes no ray query) — gating works as intended.
- **On-screen APK (L2/L3 suite):** L2 headless PASS; L3 on-screen **PASS** in
  **both orientations** once the device's HyperOS "Install via USB" toggle is on
  — in portrait (1080x2400) and in landscape (2400x1080, pre-rotated) the
  triangle renders (`pixel_check=true`), a one-finger drag changes pixels, and
  HOME→resume recreates the surface with the process alive. The device suite now
  reads the live screencap size for its centre/touch probes so it works in
  either rotation.
- **`android/frog-ferry`:** the ported pond game renders live in landscape at
  2400x1080 on Adreno (touch rows the boat) and its headless run prints
  `[general/frog-ferry] OK`.
- **Two more real-device bugs fixed while porting it:** (1) `vkQueuePresentKHR`
  returning `VK_SUBOPTIMAL_KHR`/`VK_ERROR_OUT_OF_DATE_KHR` was surfaced as a
  fatal `RhiError` through `swapchain_end_frame` — those are status codes, now
  normalized to success while `needs_recreate` schedules a rebuild; a landscape
  game otherwise aborted on its first present. (2) Linux desktop `@plat.wait_frame`
  had no `tycho_win_wait_frame` symbol (only Android/non-Linux-Unix defined it),
  so any Linux `--window` example using the async frame loop failed to link;
  `window_stub.c` now provides a desktop no-op.

## 3D pixel-diff failures: diagnosis

The advanced 3D scenes fail their *pixel-difference* assertions on SwiftShader
(e.g. `3d/hello` reports `fog_diff=0 sheen_diff=0`): a variant render (fog on,
sheen on, animated pose, …) produces bytes identical to the base render. They
render cleanly (0 validation errors) and pass on desktop Lavapipe.

A probe bisection rules out every generic RHI mechanism — each of these passes
on SwiftShader, updating state between two renders into the same target:

| Probe | Mechanism isolated | Result |
|---|---|---|
| `ubo-probe` | uniform-buffer update (also tested with the upload *after* `begin_commands`, as `render_frame` does) | OK |
| `ssbo-probe` | storage-buffer update (the material path) | OK |
| `ubo-offset-probe` | a field at offset 240 of a 272-byte UBO (exactly where `FrameUBO.fogColor` lives) | OK |
| `rt-sample-probe` | sampling a just-rendered RGBA16F target in a second pass within one command buffer (the `hdr -> tonemap -> output` shape) | OK |

Also verified: sRGB render targets, and a host→shader memory barrier (adding one
changes nothing). The `FrameUBO` CPU packing matches the shader's std140 layout
byte-for-byte (`fogColor`@240, `fogParams`@256), and the bound descriptor range
(272 bytes) covers it.

Conclusion: the buffer updates reach the GPU and are readable; the failure is in
how SwiftShader executes the complex PBR fragment shader (fog/sheen/iridescence
lobes, IBL, the post passes), not in the tycho RHI. **Confirmed on real hardware**:
the same scenes pass 54/54 on an Adreno GPU (see the real-device section above),
so this is a SwiftShader driver/shader-compilation limitation only.

Two genuine bugs surfaced during the bisection and are fixed:

1. **Descriptor-cache generation leak.** Offscreen command buffers all carried
   `gen = 0`, so the per-pipeline descriptor cache never reset slot 0's set
   cursor and descriptor pools/sets grew without bound across offscreen renders
   (a leak for offscreen-heavy callers such as `tycho_2d`). Offscreen commands
   now draw a unique generation from a device counter (`cmd_gen`).
2. **Discarded depth when SSAO/TAA sample it.** The forward pass used
   `store_op = DontCare` on the depth attachment unless a transmission batch was
   present. SSAO and TAA read the depth buffer back as a sampled texture, so on a
   driver that honours `DontCare` by discarding (Adreno/tilers) SSAO sampled an
   empty buffer and reported `delta=0` (`3d/ssao` FAIL); Lavapipe happens to keep
   the contents, masking it. The forward pass now stores depth whenever
   transmission **or** SSAO **or** TAA is active. `3d/ssao` now passes on Adreno
   (`darker≈152k delta≈5.7M`).

> Emulator note: the API-36 image is x86_64. Running **arm64** binaries under
> its ARM translation (berberis) is unreliable for complex scenes; for faithful
> headless verification on this emulator build with `TYCHO_ANDROID_ABI=x86_64`.
> Shipping artifacts remain arm64-v8a. `moon` caches link mode, so switch ABI or
> executable/.so mode with a clean `_build/native` (the runners force a relink).