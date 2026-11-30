# rhi/texture

Texture upload + sampler slot binding through `@tycho` (`Device::create_texture`, `CommandBuffer::bind_texture`).

## Run

```bash
python3 tools/build.py
./_build/native/debug/build/laplaceliu/tycho_vulkan_examples/rhi/texture/texture.exe
```

## Screenshot

![rhi/texture screenshot](./screenshot.png)

> Runs headless by default for automated verification. Pass `--window` (or `TYCHO_WINDOW=1`) to render on screen.
