# 2d/typography-gallery — high-quality text rendering (M5)

Demonstrates the M5 glyph-rendering and rich-text upgrades:

- **Gamma-corrected coverage blending** on dark and light panels (Skia
  `SkMaskGamma` idea) so perceived stroke weight stays consistent across themes.
- **4x horizontal subpixel positioning** for small axis-aligned text.
- **Gradient and stroke foreground paint** (`TextStyle::foreground_paint`).
- **Rich decoration lines**: wavy / dashed / dotted / double, underline and
  line-through (`TextDecoration`).
- **TextBlob zero-reshape replay**: a laid-out paragraph is snapshotted with
  `Paragraph::to_text_blob` and redrawn with `Canvas::draw_text_blob`, skipping
  segmentation, BiDi, GSUB/GPOS shaping and line breaking on every frame.

## Run

```
moon run --target native 2d/typography-gallery/native            # headless assert
moon run --target native 2d/typography-gallery/native -- --window # live preview
```

Uses DejaVu Sans from the system fonts (skips if absent). Pass condition:
TextBlob replay matches the source glyph set, gradient and decoration pixels are
present, and zero validation errors.