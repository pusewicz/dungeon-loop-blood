struct Present {
  float4 frame;
  float4 world;
}

[[vk::binding(0, 2)]]
Sampler2D<float4> picture;

[[vk::binding(1, 2)]]
Sampler2D<float4> glow;

[[vk::binding(0, 3)]]
ConstantBuffer<Present> present;

float3 read_glow(float2 place) {
  float2 inside = clamp(place, float2(0.5, 0.5), present.frame.xy - 0.5);
  return glow.SampleLevel(inside / present.frame.xy, 0.0).rgb;
}

[shader("fragment")]
float4 fragment_main(float4 position : SV_Position) : SV_Target0 {
  float2 place = position.xy / present.frame.z;
  float3 color = picture.SampleLevel((floor(place) + 0.5) / present.frame.xy, 0.0).rgb;
  float2 canvas = place / present.world.w;
  bool inside = all(canvas >= present.world.xy) && all(canvas < present.world.xy + present.world.z);
  if (!inside && present.world.z > 0.0) return float4(color, 1.0);
  float2 corner = floor(place - 0.5) + 0.5;
  float2 part = place - corner;
  float3 top = lerp(read_glow(corner), read_glow(corner + float2(1.0, 0.0)), part.x);
  float3 bottom = lerp(read_glow(corner + float2(0.0, 1.0)), read_glow(corner + float2(1.0, 1.0)), part.x);
  float3 halo = lerp(top, bottom, part.y) * present.frame.w;
  return float4(color + halo * (1.0 - color), 1.0);
}
