// examples/webgpu/smoke — Direct L0 `laplaceliu/tycho_webgpu/native` verification:
// adapter capabilities, buffers + readback, compute dispatch + buffer copy,
// graphics render pass + readback, mipmapped texture subregion + mip readback,
// bindless heap, timestamp query pool, error scopes, and 0 WebGPU validation errors.

fn read_f32_le(data : Bytes, idx : Int) -> Float {
  let off = idx * 4
  let bits = data[off].to_int() |
    (data[off + 1].to_int() << 8) |
    (data[off + 2].to_int() << 16) |
    (data[off + 3].to_int() << 24)
  Float::reinterpret_from_int(bits)
}

fn main {
  if !@wgpu.available() {
    println(
      "[webgpu/smoke] SKIP — no WebGPU native library: \{@wgpu.last_error()}",
    )
    return
  }
  try {
    let dev = @wgpu.Device::create("webgpu/smoke", validation=true)
    let adapter = dev.adapter_name()
    let backend = dev.backend_type()
    let max2d = dev.max_texture_dimension_2d()
    let has_bindless = dev.supports_bindless()
    let has_ts = dev.supports_timestamp_query()
    let has_mdi = dev.supports_multi_draw_indirect_count()
    let has_border = dev.supports_clamp_to_border()

    // 1. Error scope sanity check + compute shader + buffer copy + buffer readback.
    dev.push_error_scope(filter=0)
    let comp_wgsl =
      #|@group(0) @binding(0) var<storage, read_write> out_buf : array<f32>;
      #|@compute @workgroup_size(1)
      #|fn main(@builtin(global_invocation_id) gid : vec3<u32>) {
      #|  out_buf[gid.x] = f32(gid.x) * 3.0;
      #|}
    let cs = dev.create_shader(comp_wgsl)
    let cpipe = dev.create_compute_pipeline(
      cs,
      entry="main",
      bgl0=[{ binding: 0, kind: 2, visibility: 4, extra: 0 }],
    )
    let src_buf = dev.create_buffer(
      64,
      usage=@wgpu.BufferUsage::storage()
        .combine(@wgpu.BufferUsage::copy_src())
        .combine(@wgpu.BufferUsage::copy_dst()),
    )
    let dst_buf = dev.create_buffer(
      64,
      usage=@wgpu.BufferUsage::storage()
        .combine(@wgpu.BufferUsage::copy_src())
        .combine(@wgpu.BufferUsage::copy_dst()),
    )
    let cbg = cpipe.create_bind_group([@wgpu.BindEntry::uniform(0, src_buf)])
    let ccmd = dev.create_command_list()
    ccmd.begin_compute_pass()
    ccmd.set_compute_pipeline(cpipe)
    ccmd.set_compute_bind_group(0, cbg)
    ccmd.dispatch(16, 1, 1)
    ccmd.end_compute_pass()
    ccmd.copy_buffer(src_buf, dst_buf, 64)
    dev.submit(ccmd)
    let _ = dev.wait_idle()
    let dl = dst_buf.readback(dev)
    let mut compute_ok = dl.length() == 64
    if compute_ok {
      for i = 0; i < 16; i = i + 1 {
        if read_f32_le(dl, i) != Float::from_int(i) * (3.0 : Float) {
          compute_ok = false
        }
      }
    }
    let scope_err = dev.pop_error_scope()
    let scope_ok = scope_err == 0

    // 2. Render pass + readback (64x64 RGBA8 fullscreen green-ish triangle).
    let render_wgsl =
      #|@vertex
      #|fn vs_main(@builtin(vertex_index) vid : u32) -> @builtin(position) vec4<f32> {
      #|  let p = vec2<f32>(f32((vid << 1u) & 2u), f32(vid & 2u));
      #|  return vec4<f32>(p * 2.0 - vec2<f32>(1.0), 0.0, 1.0);
      #|}
      #|@fragment
      #|fn fs_main() -> @location(0) vec4<f32> {
      #|  return vec4<f32>(0.0, 1.0, 0.25, 1.0);
      #|}
    let rs = dev.create_shader(render_wgsl)
    let rpipe = dev.create_render_pipeline_ex(
      rs,
      Some(rs),
      vs_entry="vs_main",
      fs_entry="fs_main",
      color_targets=[@wgpu.ColorTargetDesc::new(@wgpu.TextureFormat::RGBA8)],
    )
    let rt = dev.create_texture(64, 64)
    let rcmd = dev.create_command_list()
    rcmd.begin_pass(rt, r=0.0, g=0.0, b=0.0, a=1.0)
    rcmd.set_pipeline(rpipe)
    rcmd.draw(3)
    rcmd.end_pass()
    dev.submit(rcmd)
    let _ = dev.wait_idle()
    let px = rt.readback(dev)
    let mid = (32 * 64 + 32) * 4
    let r = px[mid].to_int()
    let g = px[mid + 1].to_int()
    let b = px[mid + 2].to_int()
    let render_ok = r <= 2 && g >= 253 && b >= 60 && b <= 68

    // 3. Mipmapped texture + subregion upload + mip 1 readback.
    let mip_tex = dev.create_texture_ex(
      4,
      4,
      mip_levels=2,
      format=@wgpu.TextureFormat::RGBA8,
      usage=@wgpu.TextureUsage::sampled()
        .combine(@wgpu.TextureUsage::copy_src())
        .combine(@wgpu.TextureUsage::copy_dst()),
    )
    let mip1_in = Bytes::makei(2 * 2 * 4, fn(i) {
      match i % 4 {
        0 => (200 : Byte)
        1 => (100 : Byte)
        2 => (50 : Byte)
        _ => (255 : Byte)
      }
    })
    mip_tex.write_subregion(0, 0, 2, 2, mip1_in, mip_level=1)
    let mip1_out = mip_tex.readback_mip(dev, @wgpu.TextureFormat::RGBA8, mip_level=1)
    let mip_ok = mip1_out.length() == 16 &&
      mip1_out[0].to_int() == 200 &&
      mip1_out[1].to_int() == 100 &&
      mip1_out[2].to_int() == 50

    // 4. Bindless heap register/unregister/reuse when supported.
    let mut bindless_ok = true
    if has_bindless {
      let smp = dev.create_sampler()
      let heap = dev.create_bindless_heap(64)
      let s0 = heap.register(rt, smp)
      heap.unregister(s0)
      let s1 = heap.register(rt, smp)
      bindless_ok = s0 == 0 && s1 == 0
      heap.destroy()
      smp.destroy()
    }

    // 5. Timestamp query pool when supported.
    let mut ts_ok = true
    if has_ts {
      let qpool = dev.create_query_pool(2)
      let qcmd = dev.create_command_list()
      let w0 = qcmd.write_timestamp(qpool, 0)
      qcmd.copy_buffer(src_buf, dst_buf, 64)
      let w1 = qcmd.write_timestamp(qpool, 1)
      dev.submit(qcmd)
      let _ = dev.wait_idle()
      if w0 && w1 {
        let ns = qpool.resolve_ns()
        ts_ok = ns.length() == 2 && ns[1] >= ns[0]
      }
      qpool.destroy()
    }

    let errs = dev.validation_errors()
    mip_tex.destroy()
    rt.destroy()
    rpipe.destroy()
    rs.destroy()
    cbg.destroy()
    dst_buf.destroy()
    src_buf.destroy()
    cpipe.destroy()
    cs.destroy()
    dev.destroy()

    if compute_ok && render_ok && mip_ok && bindless_ok && ts_ok && scope_ok &&
      errs == 0 {
      println(
        "[webgpu/smoke] OK — \{adapter} (backend=\{backend}, max2d=\{max2d}, bindless=\{has_bindless}, ts=\{has_ts}, mdi=\{has_mdi}, border=\{has_border}, compute=true, render=(\{r},\{g},\{b}), mip=true, scope=true, 0 validation errors)",
      )
    } else {
      println(
        "[webgpu/smoke] FAIL — compute=\{compute_ok} render=\{render_ok}(\{r},\{g},\{b}) mip=\{mip_ok} bindless=\{bindless_ok} ts=\{ts_ok} scope=\{scope_ok}(\{scope_err}) errs=\{errs}",
      )
    }
  } catch {
    err => println("[webgpu/smoke] FAIL — \{err}")
  }
}
