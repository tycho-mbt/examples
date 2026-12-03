// Unified cross-target RHI host for Tycho examples (`rhi/*`, `2d/*`, `3d/*`,
// `ui/*`, `geometry/*`, `nurbs/*`, `general/*`).
//
// Bridges `@exwin.Options` (`--backend`, `--window`, `--screenshot`, `--size`,
// `--frames`) with `@app` (`wait_device_ready`, `read_texture`, `next_frame`)
// so the exact same `scene.mbt` runs identically on native (Vulkan / DX12 /
// WebGPU-native) and browser JS (WebGPU).

///|
/// Parse a CLI/env backend selector (`"vulkan"`, `"dx12"`, `"webgpu"`,
/// `"metal"`). Empty or `"auto"` selects the target's default backend.
pub fn parse_backend(name : String) -> @rhi.BackendKind? {
  if name == "" || name.equal_ignore_ascii_case("auto") {
    None
  } else if name.equal_ignore_ascii_case("vulkan") || name.equal_ignore_ascii_case("vk") {
    Some(@rhi.BackendKind::Vulkan)
  } else if name.equal_ignore_ascii_case("dx12") || name.equal_ignore_ascii_case("d3d12") {
    Some(@rhi.BackendKind::Dx12)
  } else if name.equal_ignore_ascii_case("webgpu") || name.equal_ignore_ascii_case("wgpu") {
    Some(@rhi.BackendKind::WebGpu)
  } else if name.equal_ignore_ascii_case("metal") {
    Some(@rhi.BackendKind::Metal)
  } else {
    None
  }
}

///|
/// Resolve the requested backend for `opts`, honouring explicit `backend` over
/// `--backend` / `TYCHO_BACKEND`, falling back to `BackendKind::Auto` (`None` ->
/// `Vulkan` on native, `WebGpu` on js).
fn resolve_backend(
  opts : @exwin.Options,
  explicit : @rhi.BackendKind?,
) -> @rhi.BackendKind {
  match explicit {
    Some(b) => b
    None =>
      match parse_backend(opts.backend) {
        Some(b) => b
        None =>
          match @plat.Target::current().os {
            @plat.Os::Web => @rhi.BackendKind::WebGpu
            _ => @rhi.BackendKind::Vulkan
          }
      }
  }
}

///|
/// Open a ready RHI device across native and browser targets.
///
/// On native, `Device::new_desc` creates the device synchronously and
/// `@app.wait_device_ready` returns immediately. On browser JS, this awaits the
/// `navigator.gpu` adapter/device promise so callers never need target branches.
pub async fn open_device(
  opts : @exwin.Options,
  validation? : Bool = true,
  headless? : Bool? = None,
  backend? : @rhi.BackendKind? = None,
  budget_ms? : Int = 10000,
) -> @rhi.Device raise {
  let is_headless = match headless {
    Some(h) => h
    None => !opts.window
  }
  let resolved_backend = resolve_backend(opts, backend)
  let dev = @rhi.Device::new_desc(
    @rhi.DeviceDesc::new(
      opts.name,
      validation~,
      headless=is_headless,
      backend=resolved_backend,
    ),
  )
  let ready = @app.wait_device_ready(dev, budget_ms~)
  if !ready {
    let err = @rhi.backend_error()
    dev.destroy()
    raise err
  }
  dev
}

///|
/// Read back a rendered texture across native (synchronous) and browser JS
/// (two-phase async `mapAsync`). The default budget is generous because the
/// first draw of a freshly created pipeline on a software WebGPU renderer
/// (SwiftShader / lavapipe) pays a one-off shader compilation that can take
/// tens of seconds; the readback copy queues behind that work. Real GPUs
/// resolve in milliseconds, so the larger ceiling costs nothing there.
pub async fn read_texture(
  tex : @rhi.Texture,
  budget_ms? : Int = 60000,
) -> FixedArray[Byte] raise {
  match @app.read_texture(tex, budget_ms~) {
    Some(px) => px
    None => raise @rhi.backend_error()
  }
}

///|
/// Best-effort async texture readback: returns an empty array instead of raising
/// when the backend cannot read back a texture.
pub async fn try_read_texture(
  tex : @rhi.Texture,
  budget_ms? : Int = 60000,
) -> FixedArray[Byte] {
  try {
    match @app.read_texture(tex, budget_ms~) {
      Some(px) => px
      None => FixedArray::make(0, (0 : Byte))
    }
  } catch {
    _ => FixedArray::make(0, (0 : Byte))
  }
}

///|
/// Open the interactive swapchain an example was asked for.
///
/// `enable_readback` is always on so `Swapchain::readback()` works for
/// `--screenshot`; `depth`/`depth_format`/`clear_color` follow the example's
/// own scene setup.
pub fn open(
  dev : @rhi.Device,
  opts : @exwin.Options,
  depth? : Bool = false,
  depth_format? : @rhi.TextureFormat = @rhi.TextureFormat::Depth32F,
  clear_color? : @rhi.ClearColor = @rhi.ClearColor::black(),
  present_mode? : @rhi.PresentMode = @rhi.PresentMode::Fifo,
) -> @rhi.Swapchain raise @rhi.RhiError {
  dev.create_swapchain_desc(
    @rhi.SwapchainDesc::new(
      opts.name,
      opts.width,
      opts.height,
      depth~,
      depth_format~,
      clear_color~,
      present_mode~,
      enable_readback=true,
    ),
  )
}

///|
/// Async event drain + resize adoption + frame yield (cross-target).
pub async fn poll_async(sc : @rhi.Swapchain) -> (Array[@plat.Event], Bool) noraise {
  match @app.next_frame(sc) {
    Some(events) => (events, false)
    None => ([], true)
  }
}

///|
/// Async frame stepper for cross-target interactive loops (`false` means quit).
pub async fn next_frame_async(sc : @rhi.Swapchain) -> Bool noraise {
  match @app.next_frame(sc) {
    Some(_) => true
    None => false
  }
}

///|
/// Present frames in an interactive window across native and browser targets,
/// honouring `--frames N` (default unlimited on native; browser loops yield via
/// `@app.next_frame`).
pub async fn run_window(
  sc : @rhi.Swapchain,
  opts : @exwin.Options,
  draw : (Int) -> Unit raise,
) -> Int raise {
  let mut frame = 0
  let limit = opts.frames
  while (limit < 0 || frame < limit) && next_frame_async(sc) {
    draw(frame)
    frame = frame + 1
  }
  frame
}

///|
/// Synchronous event drain for legacy native-only examples.
pub fn poll(sc : @rhi.Swapchain) -> (Array[@plat.Event], Bool) {
  let mut quit = sc.should_close()
  let events = sc.poll_events()
  for ev in events {
    match ev {
      @plat.Event::CloseRequested => quit = true
      @plat.Event::KeyDown(k, _) => if k == @plat.KeyCode::Escape { quit = true }
      _ => ()
    }
  }
  (events, quit)
}

///|
/// Synchronous frame stepper for legacy native-only examples.
pub fn next_frame(sc : @rhi.Swapchain) -> Bool {
  let (_, quit) = poll(sc)
  if quit {
    return false
  }
  try {
    sc.sync_size()
  } catch {
    _ => ()
  }
  true
}

///|
/// Save the frame just read back from `sc` when `--screenshot` was given,
/// picking the byte order from the swapchain format.
pub fn capture(
  opts : @exwin.Options,
  sc : @rhi.Swapchain,
  pixels : FixedArray[Byte],
) -> Unit {
  opts.capture(
    sc.width().to_int(),
    sc.height().to_int(),
    pixels,
    bgra=sc.color_format() == @rhi.TextureFormat::BGRA8,
  )
}

///|
/// Pack UTF-8 WGSL source text into a little-endian `FixedArray[UInt32]` word
/// stream so RHI examples never need to import any backend-specific module.
pub fn wgsl_words(source : String) -> FixedArray[UInt32] {
  let bytes = @utf8.encode(source)
  let count = bytes.length()
  let words = FixedArray::make((count + 3) / 4, (0 : UInt32))
  for i = 0; i < count; i = i + 1 {
    let shift = (i % 4) * 8
    words[i / 4] = words[i / 4] | (bytes[i].to_uint() << shift)
  }
  words
}

///|
/// Pick SPIR-V, DXIL, MSL, or combined WGSL shader words and entry names for `dev`.
pub fn select_shaders(
  dev : @rhi.Device,
  spv_vert : FixedArray[UInt32],
  spv_frag : FixedArray[UInt32],
  wgsl_source : String,
  wgsl_vs? : String = "vs_main",
  wgsl_fs? : String = "fs_main",
  dxil_vert? : FixedArray[UInt32] = [],
  dxil_frag? : FixedArray[UInt32] = [],
  msl_vert? : FixedArray[UInt32] = [],
  msl_frag? : FixedArray[UInt32] = [],
) -> (FixedArray[UInt32], FixedArray[UInt32], String, String) {
  match dev.shader_language() {
    @rhi.ShaderLanguage::Wgsl => {
      let w = wgsl_words(wgsl_source)
      (w, w, wgsl_vs, wgsl_fs)
    }
    @rhi.ShaderLanguage::Dxil =>
      if dxil_vert.length() > 0 && dxil_frag.length() > 0 {
        (dxil_vert, dxil_frag, "main", "main")
      } else {
        (spv_vert, spv_frag, "main", "main")
      }
    @rhi.ShaderLanguage::Msl =>
      if msl_vert.length() > 0 && msl_frag.length() > 0 {
        (msl_vert, msl_frag, "main0", "main0")
      } else {
        (spv_vert, spv_frag, "main", "main")
      }
    _ => (spv_vert, spv_frag, "main", "main")
  }
}

///|
/// Pick SPIR-V, DXIL, MSL, or split-stage WGSL shader words and entry names for `dev`.
pub fn select_shaders_split(
  dev : @rhi.Device,
  spv_vert : FixedArray[UInt32],
  spv_frag : FixedArray[UInt32],
  wgsl_vert : String,
  wgsl_frag : String,
  wgsl_vs? : String = "main",
  wgsl_fs? : String = "main",
  dxil_vert? : FixedArray[UInt32] = [],
  dxil_frag? : FixedArray[UInt32] = [],
  msl_vert? : FixedArray[UInt32] = [],
  msl_frag? : FixedArray[UInt32] = [],
) -> (FixedArray[UInt32], FixedArray[UInt32], String, String) {
  match dev.shader_language() {
    @rhi.ShaderLanguage::Wgsl =>
      (wgsl_words(wgsl_vert), wgsl_words(wgsl_frag), wgsl_vs, wgsl_fs)
    @rhi.ShaderLanguage::Dxil =>
      if dxil_vert.length() > 0 && dxil_frag.length() > 0 {
        (dxil_vert, dxil_frag, "main", "main")
      } else {
        (spv_vert, spv_frag, "main", "main")
      }
    @rhi.ShaderLanguage::Msl =>
      if msl_vert.length() > 0 && msl_frag.length() > 0 {
        (msl_vert, msl_frag, "main0", "main0")
      } else {
        (spv_vert, spv_frag, "main", "main")
      }
    _ => (spv_vert, spv_frag, "main", "main")
  }
}
