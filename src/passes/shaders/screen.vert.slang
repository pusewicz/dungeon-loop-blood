struct Vertex_Input {
  float2 position : POSITION;
}

struct Vertex_Output {
  float4 clip_position : SV_Position;
}

[shader("vertex")]
Vertex_Output vertex_main(Vertex_Input input) {
  Vertex_Output output;
  output.clip_position = float4(input.position, 0.0, 1.0);
  return output;
}
