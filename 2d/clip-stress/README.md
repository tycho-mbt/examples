# 2d/clip-stress — nested clip levels

Nested clipping stress for `laplaceliu/tycho_2d`.

The scene nests the three clip levels the renderer keeps apart — the hardware
scissor, one analytic rounded-rect clip the prim shader evaluates, and
depth/stencil path clips — inside each other, then adds a `ClipOp::Difference`
hole, a hard rounded clip, a blurred group layer under a rect clip,
twenty-four nested rect clips, and an empty clip over a full-screen fill.

Everything renders into the canonical 800x600 offscreen frame and is sampled
afterwards, so a regression is reported as a named check rather than a
screenshot diff. The pass-graph counters are printed too, which is what catches
the interesting case: a layer under an empty clip must be *culled at graph-build
time* (`culled_passes`), not allocated and then discarded.

```sh
cd tycho/examples
moon build --target native 2d/clip-stress/native
./_build/native/debug/build/laplaceliu/tycho_examples/2d/clip-stress/native/native.exe
```

## Screenshot

![2d/clip-stress screenshot](./screenshot.png)

> Runs headless by default. Pass `--window` for interactive display or
> `--screenshot <path>` to capture PNG.

Sample output:

```json
{"nested":true,"ring":true,"corner":true,"diff_hole":true,"diff_ring":true,
 "round_center":true,"round_corner":true,"blur_center":true,"blur_outside":true,
 "deep_center":true,"deep_outside":true,"empty_clip":true,"empty_layer":true,
 "pass_nodes":3,"culled_passes":1,"elided":0,"errors":0}
[2d/clip-stress] OK — ... empty subtree culled (1) of 3 passes, 0 validation errors
```
