# 2d/text-stress — text stress test

Two phases at 800x600:

1. ~8,000 glyphs across 40 fractional sizes per script in a single frame:
   - Latin: DejaVuSans.ttf
   - CJK: DroidSansFallbackFull.ttf
2. 200 frames of dynamic size scaling over 4,200 unique CJK ideographs
   (U+4E00..U+5F67): a sliding 240-character window re-rasterizes at a
   frame-dependent size (10..28.75px), churning the glyph atlas.

The gate asserts that the multi-page plot-LRU atlas never falls back to a
full-page reset: `atlas_resets == 0`, `atlas_full_resets == 0` and
`atlas_overflows == 0` across both phases, with more than 2,500 static glyph
entries, 6,000 primitives, and — for phase 2 — `plot_evictions > 0` (the
healthy granular reclamation path actually ran) plus a post-eviction ink
probe verifying that recycled plots re-rasterize correctly (M4 design doc
6.2; the 3-frame eviction safety window rules out in-flight tearing).

## Run

```sh
cd tycho/examples
moon build --target native 2d/text-stress/native
./_build/native/debug/build/laplaceliu/tycho_examples/2d/text-stress/native/native.exe
```

## Screenshot

![2d/text-stress screenshot](./screenshot.png)

> Runs headless by default with pixel/atlas assertions. Pass `--window` for
> interactive display or `--screenshot <path>` to capture PNG.

Sample output:

```json
{"glyphs":5040,"resets":0,"overflows":0,"prims":7881}
{"frames":200,"glyphs":51845,"resets":0,"full_resets":0,"overflows":0,"plot_evictions":191}
[2d/text-stress] OK — 5040 static glyph entries, 200 dynamic frames over 4200 CJK chars (51845 entries, 191 plot evictions), ink=869, 0 atlas resets/overflows, 0 validation errors
```
