#include "tilt.slang"

[[vk::binding(0, 2)]]
Sampler2D<float4> picture;

[[vk::binding(1, 2)]]
Sampler2D<float4> glow;

static const float3 STONE = float3(0.24, 0.22, 0.32);

float3 read_flat(float2 place) {
  return picture.SampleLevel((floor(place) + 0.5) / tilt.frame.xy, 0.0).rgb;
}

float hash(float2 place) {
  float3 mixed = frac(float3(place.xyx) * 0.1031);
  mixed += dot(mixed, mixed.yzx + 33.33);
  return frac((mixed.x + mixed.y) * mixed.z);
}

float noise(float2 place) {
  float2 cell = floor(place);
  float2 part = frac(place);
  part = part * part * (3.0 - 2.0 * part);
  float top = lerp(hash(cell), hash(cell + float2(1.0, 0.0)), part.x);
  float bottom = lerp(hash(cell + float2(0.0, 1.0)), hash(cell + float2(1.0, 1.0)), part.x);
  return lerp(top, bottom, part.y);
}

float bayer(float2 place) {
  int2 at = int2(place) & 3;
  int2 low = at & 1;
  int2 high = at >> 1;
  return (float(((low.x ^ low.y) * 2 + low.y) * 4 + (high.x ^ high.y) * 2 + high.y) + 0.5) / 16.0;
}

float3 sky_color(float2 raw) {
  float2 place = floor(raw);
  float seed = tilt.sky_low.w;
  float dither = bayer(place + 4096.0);
  float rise = saturate((place.y - 8.0) / 88.0);
  float band = floor(rise * 7.0 + dither) / 7.0;
  float3 color = lerp(tilt.sky_low.rgb, tilt.sky_top.rgb, band * (2.0 - band));
  float star = hash(place + seed);
  float twinkle = 0.55 + 0.45 * sin(tilt.heaven.w * (1.0 + 2.0 * hash(place.yx + 7.0)) + star * 900.0);
  if (star > 0.9935) color += tilt.sky_top.w * band * twinkle * (star > 0.998 ? 1.0 : 0.5) * float3(0.9, 0.9, 1.0);
  float2 way = place + 0.5 - tilt.heaven.xy;
  float distance = length(way);
  float size = tilt.land.w;
  color += tilt.moon.rgb * 0.34 * floor(saturate(1.0 - distance / (size * 4.5)) * 5.0 + dither) / 5.0;
  if (distance < size) {
    float crater = noise(way * 0.33 + seed);
    float shade = dot(way / size, normalize(float2(-0.6, 0.8)));
    color = tilt.moon.rgb * (crater > 0.62 ? 0.78 : 1.0) * (shade < -0.45 - 0.2 * dither ? 0.72 : 1.0);
  }
  float2 drift = float2(place.x * 0.021 + tilt.heaven.w * 0.02 + seed, place.y * 0.09);
  float cloud = noise(drift) * 0.6 + noise(drift * 2.3 + 11.0) * 0.4;
  float veil = floor(saturate((cloud - 0.52) * 4.0) * 3.0 + dither) / 3.0;
  color = lerp(color, lerp(tilt.ridge.rgb, tilt.sky_low.rgb, 0.45) * 1.15, veil * 0.55 * (1.0 - rise * 0.6));
  float far = 20.0 + 26.0 * noise(float2(place.x * 0.03 + seed, 3.0)) + 9.0 * noise(float2(place.x * 0.12 + seed, 9.0));
  if (place.y < far) {
    bool snow = place.y > far - 3.0 - 3.0 * hash(float2(place.x, 5.0)) && far > 40.0;
    color = lerp(tilt.ridge.rgb, tilt.sky_low.rgb, snow ? 0.75 : 0.42 - 0.2 * saturate(place.y / 40.0));
  }
  float near = 7.0 + 12.0 * noise(float2(place.x * 0.045 + seed * 2.0, 21.0));
  float tree = abs(frac(place.x / 7.0 + 0.5 * hash(float2(floor(place.x / 7.0), seed))) - 0.5) * 2.0;
  near += (1.0 - tree) * (5.0 + 5.0 * hash(float2(floor(place.x / 7.0), 31.0)));
  if (place.y < near) color = tilt.ridge.rgb * 0.72;
  return color;
}

float3 land_color(float2 place) {
  float fleck = hash(place);
  float patch = noise(place * 0.055 + 40.0);
  float3 color = tilt.land.rgb * (0.82 + 0.3 * floor(patch * 3.0 + bayer(place + 4096.0)) / 3.0);
  float2 tuft = floor(place / float2(5.0, 4.0));
  float2 inner = place - tuft * float2(5.0, 4.0);
  if (hash(tuft + 3.0) > 0.72 && inner.y < 3.0 && (inner.x == 1.0 || inner.x == 3.0)) color *= 1.32;
  if (fleck > 0.985) color *= 1.3;
  float middle = 88.0 + 3.0 * (noise(float2(place.y * 0.07, 2.0)) - 0.5);
  float side = abs(place.x + 0.5 - middle) + 2.0 * hash(float2(floor(place.y * 0.5), 1.0));
  if (side < 9.0) color = tilt.road.rgb * (fleck > 0.8 ? 1.25 : fleck < 0.12 ? 0.75 : 1.0);
  float near = saturate(1.0 - length(place + 0.5 - float2(tilt.ridge.w, tilt.moon.w)) / 58.0);
  float shine = floor(near * near * (3.0 - 2.0 * near) * 5.0 + bayer(place + 4096.0)) / 5.0;
  color = lerp(color, dot(color, float3(0.34, 0.33, 0.33)) * float3(3.4, 2.8, 2.2), shine * tilt.road.w);
  float away = saturate((0.0 - place.y - 20.0) / (tilt.heaven.z - 20.0));
  return lerp(color, lerp(tilt.ridge.rgb, tilt.sky_low.rgb, 0.3), away * away * 0.85);
}

[shader("fragment")]
float4 fragment_main(float4 position : SV_Position) : SV_Target0 {
  float2 canvas = position.xy / tilt.frame.z;
  if (!is_in_view(canvas)) return float4(tilt.back.rgb, 0.5);
  Hit hit = trace(canvas);
  if (hit.is_sky) return float4(sky_color(float2(hit.place.x - tilt.world.x, hit.height)), 0.85);
  if (!is_on_ground(hit.place)) return float4(land_color(floor(hit.place - tilt.world.xy)), focus_of(hit.depth));
  float2 cell = tilt.world.xy + floor((hit.place - tilt.world.xy) / CELL) * CELL;
  float2 local = hit.place - cell;
  float3 color;
  if (hit.face < 2) {
    color = read_flat(hit.place);
    if (hit.face == 1) color = max(color, STONE * 0.6);
    float2 inner = hit.place - tilt.world.xy;
    float2 border = min(inner, tilt.world.z - inner);
    float soft = saturate(1.0 - min(border.x, border.y) / 22.0);
    if (hit.face == 0 && soft > 0.0) {
      float blend = floor(soft * 6.0 + bayer(floor(inner) + 4096.0)) / 6.0;
      color = lerp(color, land_color(floor(inner)), saturate(blend));
    }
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
