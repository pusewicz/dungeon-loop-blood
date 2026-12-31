#include "tilt.slang"

struct Fragment_Input {
  float4 clip_position : SV_Position;
  float2 texel : TEXEL;
  float4 place : COLOR;
}

[[vk::binding(0, 2)]]
Sampler2D<float4> atlas;

[[vk::binding(1, 2)]]
Sampler2D<float4> picture;

[[vk::binding(2, 2)]]
Sampler2D<float4> glow;

[shader("fragment")]
float4 fragment_main(Fragment_Input input) : SV_Target0 {
  float2 canvas = input.clip_position.xy / tilt.frame.z;
  uint width;
  uint height;
  atlas.GetDimensions(width, height);
  float alpha = atlas.SampleLevel(input.texel / float2(width, height), 0.0).a;
  if (alpha < 0.5 || !is_in_view(canvas)) discard;
  Hit hit = trace(canvas);
  if (hit.face > 0 && hit.place.y > input.place.z) discard;
  float2 place = (floor(input.place.xy) + 0.5) / tilt.frame.xy;
  float3 color = picture.SampleLevel(place, 0.0).rgb;
  float3 halo = glow.SampleLevel(place, 0.0).rgb * tilt.frame.w;
  return float4(color + halo * (1.0 - color), focus_of(input.place.w));
}
