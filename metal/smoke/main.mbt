// examples/metal/smoke — Direct L0 `laplaceliu/tycho_metal` verification:
// device caps, Shared + Private buffers, compute shader dispatch, graphics
// render pass + readback, BindlessHeap Argument Buffers, Fence async submit,
// and 0 Metal validation errors.

fn pack_msl(src : String) -> FixedArray[UInt32] {
  let n = src.length()
  let bytes = FixedArray::make(n + 1, (0 : Byte))
  for i = 0; i < n; i = i + 1 {
    bytes[i] = (src[i].to_int() & 0xFF).to_byte()
  }
  let word_count = (n + 4) / 4
  let words = FixedArray::make(word_count, (0 : UInt32))
  for i = 0; i < n + 1; i = i + 1 {
    let shift = (i % 4) * 8
    words[i / 4] = words[i / 4] | (bytes[i].to_uint() << shift)
  }
  words
}

fn read_f32_le(buf : FixedArray[Byte], idx : Int) -> Float {
  let off = idx * 4
  let bits = buf[off].to_int() |
    (buf[off + 1].to_int() << 8) |
    (buf[off + 2].to_int() << 16) |
    (buf[off + 3].to_int() << 24)
  Float::reinterpret_from_int(bits)
}

fn main {
  if !@mtl.is_available() {
    println("[metal/smoke] SKIP — Apple Metal is not available on this platform")
    return
  }
  let dev = match @mtl.Device::create(validation=true) {
    Some(d) => d
    None => {
      println("[metal/smoke] FAIL — Device::create failed: \{@mtl.last_error()}")
      return
    }
  }
  let caps = dev.caps()

  // 1. Compute test: fill 16 floats with tid * 3.0 in Private buffer + copy to Shared buffer
  let comp_msl =
    #|#include <metal_stdlib>
    #|using namespace metal;
    #|kernel void main0(device float* outBuf [[buffer(0)]], uint tid [[thread_position_in_grid]]) {
    #|  outBuf[tid] = float(tid) * 3.0f;
    #|}
  let comp_pipe = match @mtl.ComputePipeline::create(dev, pack_msl(comp_msl), 1, 1, 1) {
    Some(p) => p
    None => {
      println("[metal/smoke] FAIL — ComputePipeline::create failed: \{@mtl.last_error()}")
      dev.destroy()
      return
    }
  }
  let priv_buf = @mtl.Buffer::create(dev, 64, storage_mode=2).unwrap()
  let read_buf = @mtl.Buffer::create(dev, 64, storage_mode=0).unwrap()
  let fence = @mtl.Fence::create(false).unwrap()
  let cmd = @mtl.CommandBuffer::begin(dev).unwrap()
  cmd.bind_compute_pipeline(comp_pipe)
  cmd.bind_buffer(0, priv_buf, 0, true)
  cmd.dispatch(16, 1, 1)
  cmd.barrier()
  cmd.copy_buffer(priv_buf, read_buf, 64)
  let _ = cmd.submit_async(fence)
  fence.wait()
  let dl = FixedArray::make(64, (0 : Byte))
  let _ = read_buf.download(dl, 64)
  let mut compute_ok = true
  for i = 0; i < 16; i = i + 1 {
    if read_f32_le(dl, i) != Float::from_int(i) * (3.0 : Float) {
      compute_ok = false
    }
  }

  // 2. Render pass + readback test: render solid green fullscreen triangle to 64x64 RGBA8
  let vs_msl =
    #|#include <metal_stdlib>
    #|using namespace metal;
    #|struct VOut { float4 pos [[position]]; };
    #|vertex VOut main0(uint vid [[vertex_id]]) {
    #|  VOut o;
    #|  float2 uv = float2((vid << 1) & 2, vid & 2);
    #|  o.pos = float4(uv * 2.0 - 1.0, 0.0, 1.0);
    #|  return o;
    #|}
  let fs_msl =
    #|#include <metal_stdlib>
    #|using namespace metal;
    #|fragment float4 main0() { return float4(0.0, 1.0, 0.25, 1.0); }
  let state = FixedArray::make(24, (0 : Int32))
  state[0] = 1
  state[4] = 1
  state[8] = -1
  let cf = FixedArray::make(1, (0 : Int32))
  let bp = FixedArray::make(8, (0 : Int32))
  bp[7] = 15
  let rpipe = match @mtl.RenderPipeline::create(
    dev,
    pack_msl(vs_msl),
    pack_msl(fs_msl),
    "main0",
    "main0",
    state,
    (0.0 : Float),
    (0.0 : Float),
    cf,
    bp,
    FixedArray::make(0, (0 : Int32)),
    FixedArray::make(0, (0 : Int32)),
  ) {
    Some(p) => p
    None => {
      println("[metal/smoke] FAIL — RenderPipeline::create failed: \{@mtl.last_error()}")
      dev.destroy()
      return
    }
  }
  let rt = @mtl.Texture::create(dev, 64, 64, 0, usage_bits=5).unwrap()
  let rcmd = @mtl.CommandBuffer::begin(dev).unwrap()
  let ctexs = FixedArray::make(1, rt.raw)
  let rtexs = FixedArray::make(1, (0 : UInt64))
  let cloads = FixedArray::make(1, (0 : Int32))
  let cstores = FixedArray::make(1, (0 : Int32))
  let rgba : FixedArray[Float] = [0.0, 0.0, 0.0, 1.0]
  let clayers = FixedArray::make(1, (0 : Int32))
  let cmips = FixedArray::make(1, (0 : Int32))
  let _ = rcmd.begin_render_pass(
    ctexs, rtexs, cloads, cstores, rgba, clayers, cmips, 1,
    (0 : UInt64), 0, 0, (1.0 : Float), 0, 0, (0 : UInt32), 0, 0,
  )
  rcmd.bind_render_pipeline(rpipe)
  rcmd.draw(3, 1, 0, 0)
  rcmd.end_render_pass()
  let _ = rcmd.end_wait()
  let px = FixedArray::make(64 * 64 * 4, (0 : Byte))
  let _ = rt.readback(0, 0, px)
  let mid = (32 * 64 + 32) * 4
  let r = px[mid].to_int()
  let g = px[mid + 1].to_int()
  let b = px[mid + 2].to_int()
  let render_ok = r <= 2 && g >= 253 && b >= 60 && b <= 68

  // 3. Bindless Argument Buffer test (when Tier 2 supported)
  let mut bindless_ok = true
  if caps.arg_buf_tier >= 1 {
    let smp = @mtl.Sampler::create(
      dev, true, true, false, 2, 2, 2, 0, (1.0 : Float), (0.0 : Float), (16.0 : Float), -1,
    ).unwrap()
    let heap = @mtl.BindlessHeap::create(dev, 64).unwrap()
    let s0 = heap.register_texture(rt, smp)
    heap.unregister_texture(s0.to_int())
    let s1 = heap.register_texture(rt, smp)
    bindless_ok = s0 == 0 && s1 == 0
    heap.destroy()
    smp.destroy()
  }

  let errs = dev.validation_errors()
  rt.destroy()
  rpipe.destroy()
  fence.destroy()
  read_buf.destroy()
  priv_buf.destroy()
  comp_pipe.destroy()
  dev.destroy()

  if compute_ok && render_ok && bindless_ok && errs == 0 {
    println(
      "[metal/smoke] OK — \{caps.name} (argBufTier=\{caps.arg_buf_tier}, maxMSAA=\{caps.max_samples}x, d24s8=\{caps.d24s8_supported}, compute=true, render=(\{r},\{g},\{b}), bindless=\{bindless_ok}, 0 validation errors)",
    )
  } else {
    println(
      "[metal/smoke] FAIL — compute=\{compute_ok} render=\{render_ok}(\{r},\{g},\{b}) bindless=\{bindless_ok} errs=\{errs}",
    )
  }
}
