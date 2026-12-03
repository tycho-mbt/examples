# 2d/path-effects — the PathEffect chain

Seven rows, ten cells each, one effect per row, all drawn through
`Canvas::draw_path` with the effect carried on `Paint::path_effect`:

| row | effect | what it shows |
| --- | ------ | ------------- |
| 0 | `Dash` | marching dashes, phase stepped per cell |
| 1 | `Corner` | sharp star vertices rounded by 1.5–9 px |
| 2 | `Discrete` | seeded jitter along the outline (stable across frames) |
| 3 | `Trim` | 10–100 % progress rings from the same source path |
| 4 | `Path1D(...Rotate)` | a triangle stamped along the outline, tangent-aligned |
| 5 | `Compose(Corner, Dash)` | dash first, then round the dash ends |
| 6 | `Discrete` | a second-seed jitter row |

Plus two composite rows: `Sum(Dash(a), Dash(b))` of two complementary dash
patterns looks like a solid line again, and `Path1D(...Morph)` stamps dots along
a sine wave with curvature-driven squashing.

## Checks

The gate is CPU-side and backend-independent:

* every recorded `DrawPath` op has non-empty geometry (`empty_paths == 0`);
* recorded op count equals `rows * cols + 2` (`draws == expected`);
* no path escapes the canvas by more than its own effect expansion;
* zero validation errors.

```json
{"draws":72,"expected":72,"empty_paths":0,"outside":0,"draw_calls":2,"coverage_draws":1,"validation_errors":0}
[2d/path-effects] OK — 72 effect draws recorded, 0 empty paths, 0 validation errors
```

## Run

```sh
cd tycho/examples
moon build --target native 2d/path-effects/native
./_build/native/debug/build/laplaceliu/tycho_examples/2d/path-effects/native/native.exe --screenshot /tmp/path-effects.png
```

## Screenshot

![2d/path-effects screenshot](./screenshot.png)

> Headless by default. `--window` for interactive display, `--screenshot <path>`
> to capture a PNG.
