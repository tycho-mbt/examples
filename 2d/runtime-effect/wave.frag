#version 450

// M4 runtime-effect demo: concentric wave ripple modulating a two-colour
// gradient. Returns premultiplied RGBA in the prim's local space.

layout(std140, binding = 4) uniform UBO {
  vec4 color_a;   // RGB of the first gradient colour + unused
  vec4 color_b;   // RGB of the second gradient colour + wave frequency
  vec4 misc;      // x = time, y = amplitude, z = center_x, w = center_y
} ubo;

vec4 tycho_main(vec2 frag_coord) {
  vec2 center = vec2(ubo.misc.z, ubo.misc.w);
  vec2 d = frag_coord - center;
  float r = length(d);
  float freq = ubo.color_b.w;
  float wave = sin(r * freq - ubo.misc.x * 6.2831853) * 0.5 + 0.5;
  float amp = ubo.misc.y;
  float ring = smoothstep(0.35, 0.65, wave) * amp
    + (1.0 - smoothstep(0.30, 0.70, wave)) * (1.0 - amp);
  vec3 rgb = mix(ubo.color_a.rgb, ubo.color_b.rgb, ring);
  // Soft radial fade so the quad reads as a blob rather than a clipped rect.
  float alpha = 1.0 - smoothstep(70.0, 150.0, r);
  return vec4(rgb * alpha, alpha);
}
