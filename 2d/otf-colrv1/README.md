# 2d/otf-colrv1 — multi-format fonts & COLRv1 vector color glyphs (M5)

Verifies the M5 font-format upgrades:

- **CFF / CFF2 (`.otf`)** cubic outlines via the pure-MoonBit Type 2 CharString
  interpreter (`FontFace::outline_format`).
- **TrueType Collections (`.ttc`)** via `FontFace::from_bytes(face_index)` and
  `FontFace::collection_count`.
- **COLRv1 + CPAL** vector color emoji rendered as native paths / gradients
  (no bitmap scaling), both through the paragraph pipeline and directly with
  `FontFace::render_colr_glyph` at high zoom.
- **COLRv0** layered color glyphs (Twemoji).

## Fixtures

The COLR fixtures are optional and fetched into `testdata/fonts`:

```
python tools/fetch-test-fonts.py
```

Without them the example prints `SKIP`. CFF (Manjari) and the CJK TTC are read
from the system font directories.

## Run

```
moon run --target native 2d/otf-colrv1/native            # headless assert
moon run --target native 2d/otf-colrv1/native -- --window # live preview
```

Pass condition: COLRv1 detected, colorful vector-emoji pixels present, and zero
Vulkan/WebGPU validation errors.