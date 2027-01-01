static const int CELLS = 11;
static const float CELL = 16.0;
static const int MARCH_STEPS = 16;

struct Tilt {
  float4 frame;
  float4 world;
  float4 camera;
  float4 lens;
  float4 focus;
  float4 back;
  float4 view;
  float4 sky_top;
  float4 sky_low;
  float4 ridge;
  float4 moon;
  float4 land;
  float4 road;
  float4 heaven;
  float4 walls[3];
}

[[vk::binding(0, 3)]]
ConstantBuffer<Tilt> tilt;

struct Hit {
  float2 place;
  float height;
  float depth;
  int face;
  bool is_sky;
}

bool is_wall(float2 place) {
  int2 cell = int2(floor((place - tilt.world.xy) / CELL));
  if (any(cell < 0) || any(cell >= CELLS)) return false;
  uint row = uint(tilt.walls[cell.y / 4][cell.y % 4] + 0.5);
  return ((row >> uint(cell.x)) & 1u) == 1u;
}

bool is_in_view(float2 canvas) {
  return all(canvas >= tilt.view.xy) && all(canvas < tilt.view.zw);
}

bool is_on_ground(float2 place) {
  return all(place >= tilt.world.xy) && all(place < tilt.world.xy + tilt.world.z);
}

float3 ray_place(float2 slope, float depth) {
  float along = tilt.lens.y * tilt.lens.w - depth * (tilt.lens.w + slope.y * tilt.lens.z);
  float height = tilt.lens.y * tilt.lens.z - depth * (tilt.lens.z - slope.y * tilt.lens.w);
  return float3(tilt.camera.x + slope.x * depth, tilt.camera.y + along, height);
}

Hit trace(float2 canvas) {
  float2 slope = float2(canvas.x - tilt.camera.z, tilt.camera.w - canvas.y) / tilt.lens.x;
  float fall = tilt.lens.z - slope.y * tilt.lens.w;
  float first = (tilt.lens.y * tilt.lens.z - tilt.world.w) / fall;
  float last = tilt.lens.y * tilt.lens.z / fall;
  Hit hit;
  hit.place = ray_place(slope, last).xy;
  hit.height = 0.0;
  hit.depth = last;
  hit.face = 0;
  hit.is_sky = false;
  float horizon = tilt.world.y - tilt.heaven.z;
  float end = (tilt.camera.y + tilt.lens.y * tilt.lens.w - horizon) / max(tilt.lens.w + slope.y * tilt.lens.z, 0.01);
  if (fall <= 0.01 || end < last) {
    float3 at = ray_place(slope, end);
    hit.place = at.xy;
    hit.height = at.z;
    hit.depth = end;
    hit.is_sky = true;
    return hit;
  }
  float2 from = ray_place(slope, first).xy - tilt.world.xy;
  float2 to = hit.place - tilt.world.xy;
  if (any(max(from, to) < 0.0) || any(min(from, to) > tilt.world.z)) return hit;
  float before = first;
  for (int index = 0; index <= MARCH_STEPS; index++) {
    float depth = lerp(first, last, float(index) / float(MARCH_STEPS));
    float3 at = ray_place(slope, depth);
    if (!is_wall(at.xy)) {
      before = depth;
      continue;
    }
    if (index == 0) {
      hit.face = 1;
    } else {
      float inside = depth;
      for (int turn = 0; turn < 6; turn++) {
        float middle = (before + inside) * 0.5;
        if (is_wall(ray_place(slope, middle).xy)) inside = middle; else before = middle;
      }
      depth = inside;
      at = ray_place(slope, depth);
      float2 outside = ray_place(slope, before).xy;
      hit.face = floor((outside.y - tilt.world.y) / CELL) != floor((at.y - tilt.world.y) / CELL) ? 2 : 3;
    }
    hit.place = at.xy;
    hit.height = at.z;
    hit.depth = depth;
    return hit;
  }
  return hit;
}

float focus_of(float depth) {
  float away = depth - tilt.focus.x;
  float part = saturate((abs(away) - tilt.focus.y) / tilt.focus.z);
  return 0.5 + 0.5 * sign(away) * part;
}
