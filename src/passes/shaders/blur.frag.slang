static const int REACH = 8;

struct Blur {
  float4 frame;
}

[[vk::binding(0, 2)]]
Sampler2D<float4> picture;

[[vk::binding(0, 3)]]
ConstantBuffer<Blur> blur;

[shader("fragment")]
float4 fragment_main(float4 position : SV_Position) : SV_Target0 {
  float3 sum = float3(0.0, 0.0, 0.0);
  float total = 0.0;
  for (int index = -REACH; index <= REACH; index++) {
    float weight = exp(-float(index * index) / 22.0);
    float2 place = clamp(position.xy + blur.frame.zw * float(index), float2(0.5, 0.5), blur.frame.xy - 0.5);
    float4 value = picture.SampleLevel(place / blur.frame.xy, 0.0);
    sum += value.rgb * value.a * weight;
    total += weight;
  }
  return float4(sum / total, 1.0);
}
