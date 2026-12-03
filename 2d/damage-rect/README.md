# `2d/damage-rect`

Dirty-rect repaint for `laplaceliu/tycho_2d`.

A 8x6 tile grid is rendered once and its pixels are kept. The same display list
is then replayed with one tile recoloured under `damage = <that tile>`:

* the damaged tile shows the new colour,
* all 47 other tiles stay **byte-identical**, including the untouched corners of
  the target,
* the reported `prims` collapses from 48 to 1 — this is the static R-Tree prune,
  the only ops that reach the renderer are the ones whose recorded bounds touch
  the dirty rect,
* a damage rect outside the target is a no-op (it must not leave an unended
  command buffer behind),
* a damage rect spanning two tiles repaints both and nothing else.

```
python tools/run-gates.py 2d          # or:
../../_build/native/debug/build/laplaceliu/tycho_examples/2d/damage-rect/native/native.exe
```

Flags: `--window` for a live preview, `--screenshot <path>` for a PNG.
