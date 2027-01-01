struct Scenery {
  float4 size;
  float4 camera;
  float4 lens;
}

struct Vertex_Input {
  float2 place : POSITION;
  float2 texel : TEXEL;
  float4 color : COLOR;
  float height : HEIGHT;
}

struct Vertex_Output {
  float4 clip_position : SV_Position;
  float2 texel : TEXEL;
  float4 color : COLOR;
  float depth : DEPTH;
}

[[vk::binding(0, 1)]]
ConstantBuffer<Scenery> scenery;

[shader("vertex")]
Vertex_Output vertex_main(Vertex_Input input) {
  float2 away = input.place - scenery.camera.xy;
  float depth = scenery.lens.y - away.y * scenery.lens.w - input.height * scenery.lens.z;
  float2 slope = float2(away.x, away.y * scenery.lens.z - input.height * scenery.lens.w) * scenery.lens.x;
  float2 shown = (scenery.camera.zw * depth + slope) / scenery.size.xy;
  Vertex_Output output;
  output.clip_position = float4(shown.x * 2.0 - depth, depth - shown.y * 2.0, 0.0, depth);
  output.texel = input.texel;
  output.color = input.color;
  output.depth = depth;
  return output;
}
