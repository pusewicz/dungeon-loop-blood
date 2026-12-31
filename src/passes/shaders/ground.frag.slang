#include "tilt.slang"

[[vk::binding(0, 2)]]
Sampler2D<float4> picture;

[[vk::binding(1, 2)]]
Sampler2D<float4> glow;

static const float3 STONE = float3(0.24, 0.22, 0.32);

float3 read_flat(float2 place) {
  return picture.SampleLevel((floor(place) + 0.5) / tilt.frame.xy, 0.0).rgb;
}

[shader("fragment")]
float4 fragment_main(float4 position : SV_Position) : SV_Target0 {
  float2 canvas = position.xy / tilt.frame.z;
  if (!is_in_view(canvas)) return float4(tilt.back.rgb, 0.5);
  Hit hit = trace(canvas);
  if (!is_on_ground(hit.place)) return float4(tilt.back.rgb * lerp(1.0, 0.5, saturate((hit.depth - tilt.focus.x) / 140.0)), focus_of(hit.depth));
  float2 cell = tilt.world.xy + floor((hit.place - tilt.world.xy) / CELL) * CELL;
  float2 local = hit.place - cell;
  float3 color;
  if (hit.face < 2) {
    color = read_flat(hit.place);
    if (hit.face == 1) color = max(color, STONE * 0.6);
  } else {
    float across = hit.face == 2 ? local.x : local.y;
    float down = clamp((1.0 - hit.height / tilt.world.w) * CELL, 0.0, 15.9);
    float2 open = hit.face == 2 ? cell + float2(across, CELL + 3.0) : hit.place + float2(tilt.camera.x > hit.place.x ? 4.0 : -4.0, 0.0);
    float brick = fmod(floor(down / 4.0), 2.0) * 4.0;
    bool mortar = fmod(floor(down), 4.0) == 3.0 || fmod(floor(across) + brick, 8.0) == 7.0;
    float3 light = 0.4 + 5.0 * glow.SampleLevel(open / tilt.frame.xy, 0.0).rgb;
    color = STONE * light * (mortar ? 0.45 : 1.0) * (hit.face == 2 ? 1.0 : 0.7) * (0.5 + 0.5 * hit.height / tilt.world.w);
    color = max(color, read_flat(cell + float2(across, down)) * 0.3);
  }
  float3 halo = glow.SampleLevel(floor(hit.place) / tilt.frame.xy, 0.0).rgb * tilt.frame.w;
  return float4(color + halo * (1.0 - color), focus_of(hit.depth));
}
