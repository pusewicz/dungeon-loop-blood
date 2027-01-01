#include "tilt.slang"

struct Fragment_Input {
  float4 clip_position : SV_Position;
  float2 texel : TEXEL;
  float4 color : COLOR;
  float depth : DEPTH;
}

[[vk::binding(0, 2)]]
Sampler2D<float4> atlas;

static const float3 STONE = float3(0.3, 0.29, 0.4);

[shader("fragment")]
float4 fragment_main(Fragment_Input input) : SV_Target0 {
  if (!is_in_view(input.clip_position.xy / tilt.frame.z)) discard;
  uint width;
  uint height;
  atlas.GetDimensions(width, height);
  float4 tile = atlas.SampleLevel(input.texel / float2(width, height), 0.0);
  if (tile.a < 0.5 && input.color.a < 0.5) discard;
  float3 color = tile.a < 0.5 ? STONE * 0.5 : lerp(STONE, tile.rgb, input.color.a < 0.5 ? 1.0 : 0.55);
  if (input.color.a > 1.5) color = tile.rgb;
  return float4(color * input.color.rgb, focus_of(input.depth));
}
