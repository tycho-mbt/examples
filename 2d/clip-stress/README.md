# `2d/clip-stress`

Nested clipping stress for `laplaceliu/tycho_2d`.

The scene nests the three clip levels the renderer keeps apart — the hardware
scissor, one analytic rounded-rect clip the prim shader evaluates, and
depth/stencil path clips — inside each other, then adds a `ClipOp::Difference`
hole, twenty-four nested rect clips, an empty clip over a full-screen fill, and a
blurred group layer whose clip intersection is empty.

Everything renders into one 320x240 offscreen target and is sampled afterwards,
so a regression is reported as a named check rather than a screenshot diff. The
pass-graph counters are printed too, which is what catches the interesting case:
the layer under the empty clip must be *culled at graph-build time*, not
allocated and then discarded.

```
python tools/run-gates.py 2d          # or:
../../.build/native/debug/build/laplaceliu/tycho_examples/2d/clip-stress/native/native.exe
```

Flags: `--window` for a live preview, `--screenshot <path>` for a PNG.
