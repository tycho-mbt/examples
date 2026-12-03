# 2d/damage-rect — dirty-rect repaint

Dirty-rect repaint for `laplaceliu/tycho_2d`.

An 11x8 tile grid is rendered once into the canonical 800x600 frame and its
pixels are kept. The same display list is then replayed with one tile recoloured
under `damage = <that tile>`:

* the damaged tile shows the new colour,
* all 87 other tiles stay **byte-identical**, including the untouched corners of
  the target,
* the submitted `prims` collapses from 88 to 1 — this is the static R-Tree
  prune, the only ops that reach the renderer are the ones whose recorded bounds
  touch the dirty rect,
* a damage rect outside the target is a no-op (it must not leave an unended
  command buffer behind),
* a damage rect spanning two tiles repaints both and nothing else.

```sh
cd tycho/examples
moon build --target native 2d/damage-rect/native
./_build/native/debug/build/laplaceliu/tycho_examples/2d/damage-rect/native/native.exe
```

## Screenshot

![2d/damage-rect screenshot](./screenshot.png)

> Runs headless by default. Pass `--window` for interactive display or
> `--screenshot <path>` to capture PNG.

Sample output:

```json
{"damaged_tile":true,"untouched":true,"pruned":true,"pass":true,"miss":true,
 "span":true,"span_rest":true,"full_prims":88,"damage_prims":2,"entities":1,
 "errors":0}
[2d/damage-rect] OK — 1 of 88 prims repainted (2 submitted, 1 entities), ...
```
