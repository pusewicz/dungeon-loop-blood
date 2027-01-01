static const int MAX_LIGHTS = 24;
static const int MAX_WAVES = 6;
static const int CELLS = 11;
static const float CELL = 16.0;
static const float SHADES = 5.0;
static const float WAVE_REACH = 70.0;
static const float POOL_ROUND = 6.0;

struct Scene {
  float4 frame;
  float4 world;
  float4 shadow;
  float4 bright;
  float4 iris;
  float4 mood;
  float4 solid[3];
  float4 water[3];
  float4 lights[MAX_LIGHTS * 2];
  float4 waves[MAX_WAVES];
}

[[vk::binding(0, 2)]]
Sampler2D<float4> picture;

[[vk::binding(0, 3)]]
ConstantBuffer<Scene> scene;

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
  int fine = (low.x ^ low.y) * 2 + low.y;
  int coarse = (high.x ^ high.y) * 2 + high.y;
  return (float(fine * 4 + coarse) + 0.5) / 16.0;
}

bool has_bit(float4 rows[3], int2 cell) {
  if (any(cell < 0) || any(cell >= CELLS)) return false;
  uint row = uint(rows[cell.y / 4][cell.y % 4] + 0.5);
  return ((row >> uint(cell.x)) & 1u) == 1u;
}

int2 cell_of(float2 place) {
  return int2(floor((place - scene.world.xy) / CELL));
}

float3 read_picture(float2 place) {
  float2 inside = clamp(place, float2(0.5, 0.5), scene.frame.xy - 0.5);
  return picture.SampleLevel(inside / scene.frame.xy, 0.0).rgb;
}

float clear_way(float2 from, float2 to) {
  int2 first = cell_of(from);
  int2 last = cell_of(to);
  float2 way = to - from;
  int steps = clamp(int(length(way) / 3.0), 1, 40);
  for (int index = 1; index < steps; index++) {
    int2 cell = cell_of(from + way * (float(index) / float(steps)));
    if (all(cell == first) || all(cell == last)) continue;
    if (has_bit(scene.solid, cell)) return 0.0;
  }
  return 1.0;
}

float2 push_of_waves(float2 place) {
  float2 push = float2(0.0, 0.0);
  int count = int(scene.world.w);
  for (int index = 0; index < count; index++) {
    float4 wave = scene.waves[index];
    float2 way = place - wave.xy;
    float distance = max(length(way), 0.001);
    float band = (distance - wave.z * WAVE_REACH) / 7.0;
    push += way / distance * exp(-band * band) * wave.w * (1.0 - wave.z) * sin(band * 2.0 + 1.6);
  }
  return push;
}

float shore_distance(float2 place) {
  int2 cell = cell_of(place);
  float2 local = place - scene.world.xy - float2(cell) * CELL - CELL * 0.5;
  int2 side = int2(local.x < 0.0 ? -1 : 1, local.y < 0.0 ? -1 : 1);
  bool across = has_bit(scene.water, cell + int2(side.x, 0));
  bool down = has_bit(scene.water, cell + int2(0, side.y));
  float2 gap = CELL * 0.5 - abs(local);
  if (across && down) return 8.0;
  if (across) return gap.y;
  if (down) return gap.x;
  float2 inner = max(POOL_ROUND - gap, 0.0);
  return POOL_ROUND - length(inner) + max(min(gap.x, gap.y) - POOL_ROUND, 0.0);
}

float3 water_color(float2 place, float seconds) {
  int2 cell = cell_of(place);
  int shore = cell.y;
  for (int index = 0; index < CELLS; index++) {
    if (!has_bit(scene.water, int2(cell.x, shore - 1))) break;
    shore--;
  }
  float top = scene.world.y + float(shore) * CELL;
  float depth = place.y - top;
  float sway = sin(place.y * 0.9 + seconds * 2.4) + sin(place.y * 0.37 - seconds * 1.7);
  float2 mirror = float2(place.x + floor(sway * (0.5 + depth * 0.03) + 0.5), top - depth * 1.2 - 1.0);
  float3 reflected = has_bit(scene.water, cell_of(mirror)) ? float3(0.05, 0.08, 0.16) : read_picture(mirror);
  float ripple = noise(float2(place.x * 0.16 + seconds * 0.5, place.y * 0.42 - seconds * 0.35));
  float glint = step(0.77, ripple);
  float3 deep = lerp(float3(0.09, 0.22, 0.42), float3(0.05, 0.11, 0.27), saturate(depth / 40.0));
  float light = dot(reflected, float3(0.3, 0.55, 0.15));
  float3 cool = lerp(reflected, light * float3(0.7, 0.95, 1.25), 0.65);
  float foam = step(shore_distance(place), 1.0 + step(0.62, noise(place * 0.3 + seconds * 0.4)));
  return deep + cool * 0.55 * exp(-depth * 0.025) + glint * float3(0.2, 0.36, 0.46) + foam * float3(0.26, 0.36, 0.42);
}

float3 base_color(float2 place, float seconds) {
  if (has_bit(scene.water, cell_of(place))) {
    return shore_distance(place) > 0.0 ? water_color(place, seconds) : float3(0.09, 0.09, 0.149);
  }
  return read_picture(place);
}

[shader("fragment")]
float4 fragment_main(float4 position : SV_Position) : SV_Target0 {
  float seconds = scene.frame.z;
  float2 raw = floor(position.xy / scene.iris.w) + 0.5;
  if (any(raw < scene.world.xy) || any(raw >= scene.world.xy + scene.world.z)) {
    if (scene.world.z > 0.0) return float4(read_picture(raw), 0.0);
  }
  float2 place = floor(raw + push_of_waves(raw)) + 0.5;
  float hurt = scene.mood.x;
  float3 color = base_color(place, seconds);
  if (hurt > 0.0) {
    float split = ceil(hurt * 2.0);
    color.r = base_color(place + float2(split, 0.0), seconds).r;
    color.b = base_color(place - float2(split, 0.0), seconds).b;
  }
  float level = scene.shadow.w;
  float3 tint = scene.bright.rgb * level;
  int count = int(scene.frame.w);
  for (int index = 0; index < count; index++) {
    float4 light = scene.lights[index * 2];
    float4 glow = scene.lights[index * 2 + 1];
    float2 way = light.xy - place;
    float distance = length(way);
    float flicker = 1.0 + 0.05 * sin(seconds * 6.1 + float(index) * 2.3) + 0.04 * sin(seconds * 10.7 + float(index) * 4.1);
    float radius = light.z * flicker;
    if (distance >= radius) continue;
    float2 side = distance > 0.5 ? float2(-way.y, way.x) / distance * 3.0 : float2(0.0, 0.0);
    float seen = (clear_way(place, light.xy) * 2.0 + clear_way(place, light.xy + side) + clear_way(place, light.xy - side)) * 0.25;
    float fall = 1.0 - distance / radius;
    float amount = fall * fall * (3.0 - 2.0 * fall) * light.w * seen;
    level += amount;
    tint += glow.rgb * amount;
  }
  float threshold = bayer(raw);
  float shade = floor(min(level, 1.25) * SHADES + threshold) / SHADES;
  float3 hue = tint / max(level, 0.001);
  float3 lit = color * lerp(scene.shadow.rgb * scene.shadow.w * 2.0, hue, saturate(shade));
  lit += hue * max(shade - 0.4, 0.0) * 0.09;
  float luminance = dot(color, float3(0.3, 0.55, 0.15));
  float glow_out = saturate(shade - 0.55) * luminance;
  float2 border = min(raw - scene.world.xy, scene.world.xy + scene.world.z - raw);
  float mist = scene.bright.w * saturate((min(border.x, border.y) - 4.0) / 28.0);
  if (mist > 0.0) {
    float cloud = noise(raw * float2(0.022, 0.05) + float2(seconds * 0.22, 0.0)) * 0.65 + noise(raw * float2(0.06, 0.11) - float2(seconds * 0.3, seconds * 0.05)) * 0.35;
    float veil = floor(saturate((cloud - 0.42) * 2.4) * mist * 4.0 + threshold) / 4.0;
    lit = lerp(lit, scene.shadow.rgb * (0.35 + 0.4 * saturate(level)), veil * 0.55);
  }
  float2 middle = (raw - scene.world.xy) / max(scene.world.z, 1.0) * 2.0 - 1.0;
  float rim = saturate(dot(middle, middle) - 0.75);
  float danger = scene.mood.y * (0.75 + 0.25 * sin(seconds * 5.0));
  lit = lerp(lit, float3(0.36, 0.08, 0.16), step(threshold, rim * danger));
  lit = lerp(lit, dot(lit, float3(0.3, 0.55, 0.15)) * scene.shadow.rgb, scene.mood.z);
  float open = scene.iris.z - length(raw - scene.iris.xy) + (threshold - 0.5) * 12.0;
  if (open < 0.0) return float4(color * scene.shadow.rgb * 0.45, 0.0);
  return float4(lit, glow_out);
}
