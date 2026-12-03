# 2d/pathops-torture — boolean ops against their own definition

Six hostile shapes (rect, 7-point star, self-intersecting pentagram, bowtie,
EvenOdd ring, rounded rect) are combined pairwise with all five ops
(`Union`, `Intersect`, `Difference`, `Xor`, `ReverseDifference`).

Every result is verified the same way: a `96x96` sample grid over the operands'
bounds is classified by the inputs (`Path::contains`) and by the result, and the
two must agree. Samples within 0.75 px of an operand's boundary are ignored,
because a polygonal result may legitimately land on either side there.

The scene renders each shape's outline with the fill of `shape[i] op shape[i+1]`
re-centred into its cell, cycling through the ops.

## Checks

* mismatch ratio `<= 1%` (measured: **0** mismatches in 1,658,880 samples);
* every boolean result is free of self-intersections;
* zero validation errors.

```json
{"cases":180,"samples":1658880,"mismatches":0,"mismatch_ratio":0,"empty_results":20,"self_intersecting":0}
[2d/pathops-torture] OK — 180 op cases, 1658880 samples, mismatch ratio 0, 0 validation errors
```

`empty_results` counts the expected empty outcomes (for example `bowtie` minus
`rect` when the bowtie is fully inside the rect, or `ReverseDifference` of a
shape against its superset).

## Run

```sh
cd tycho/examples
moon build --target native 2d/pathops-torture/native
./_build/native/debug/build/laplaceliu/tycho_examples/2d/pathops-torture/native/native.exe --screenshot /tmp/pathops.png
```

## Screenshot

![2d/pathops-torture screenshot](./screenshot.png)

> Headless by default. `--window` for interactive display, `--screenshot <path>`
> to capture a PNG.
