#include "tilt.slang"

[[vk::binding(0, 2)]]
Sampler2D<float4> picture;

static const int TAPS = 48;
static const float TURN = 2.3999632;

[shader("fragment")]
float4 fragment_main(float4 position : SV_Position) : SV_Target0 {
  float2 size = tilt.frame.xy * tilt.frame.z;
  float4 middle = picture.SampleLevel(position.xy / size, 0.0);
  if (!is_in_view(position.xy / tilt.frame.z)) return float4(middle.rgb, 1.0);
  float reach = tilt.focus.w * tilt.frame.z;
  float own = middle.a * 2.0 - 1.0;
  float3 sum = middle.rgb;
  float total = 1.0;
  for (int index = 0; index < TAPS; index++) {
    float distance = sqrt((float(index) + 0.5) / float(TAPS)) * reach;
    float angle = float(index) * TURN;
    float2 place = position.xy + float2(cos(angle), sin(angle)) * distance;
    if (!is_in_view(place / tilt.frame.z)) continue;
    float4 tap = picture.SampleLevel(place / size, 0.0);
    float other = tap.a * 2.0 - 1.0;
    float spread = other > own ? min(abs(other), abs(own)) : abs(other);
    float bright = dot(tap.rgb, float3(0.3, 0.55, 0.15));
    float weight = saturate(spread * reach - distance + 0.5) * (1.0 + 3.0 * bright * bright);
    sum += tap.rgb * weight;
    total += weight;
  }
  return float4(sum / total, 1.0);
}
