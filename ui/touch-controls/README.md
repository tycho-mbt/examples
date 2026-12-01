# ui/touch-controls

A touch-first control panel built with `laplaceliu/tycho_ui` over `tycho_2d` and
`@tycho`: a tap counter with large `-`/`+` targets, a brightness slider, a
haptics switch and a row of colour chips, all driven by reactive `Signal[T]`.

It demonstrates the **pointer path a finger uses on Android**: the headless
verification drives `WidgetTester.tap` (the same hit-testing / gesture dispatch
as a real touch), then asserts both the resulting signal state and rendered
pixels. `--window` runs the panel live through `AppRunner`.

Cross-target (`native` / `js` / `android`). On Android the on-screen surface
adopts the host portrait size; the verified frame below is the portrait
420x760 canvas (Android examples are not bound by the desktop 800x600 contract —
see [`../ANDROID.md`](../ANDROID.md)).

## Run

```bash
python3 tools/build.py
./_build/native/debug/build/laplaceliu/tycho_examples/ui/touch-controls/touch-controls.exe
```

Expected:

```text
[ui/touch-controls] OK — tap counter=2, brightness=0.5, 0 validation errors
```

On Android (headless over adb, with fonts pushed):

```bash
python3 tools/android/run-example.py ui/touch-controls
```

## Screenshot

![ui/touch-controls screenshot](./screenshot.png)

> Pass `--window` (or `TYCHO_WINDOW=1`) for interactive exploration, or
> `--screenshot <path>` to capture a PNG.