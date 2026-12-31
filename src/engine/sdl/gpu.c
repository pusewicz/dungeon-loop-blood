#include <SDL3/SDL.h>
#include <stdint.h>

#ifdef __APPLE__
#define SHADER_PROPERTY SDL_PROP_GPU_DEVICE_CREATE_SHADERS_MSL_BOOLEAN
#define SHADER_FORMAT SDL_GPU_SHADERFORMAT_MSL
#else
#define SHADER_PROPERTY SDL_PROP_GPU_DEVICE_CREATE_SHADERS_SPIRV_BOOLEAN
#define SHADER_FORMAT SDL_GPU_SHADERFORMAT_SPIRV
#endif

#define PICTURE_FORMAT SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM
#define VULKAN_1_1 (1u << 22 | 1u << 12)

enum {
  TARGET_READY,
  TARGET_SKIPPED,
  TARGET_FAILED,
};

enum {
  MAX_ATTRIBUTES = 8,
  MAX_TEXTURES = 4,
  TEXT_SIZE = 256,
};

typedef struct {
  SDL_GPUBuffer *buffer;
  SDL_GPUTransferBuffer *transfer;
  uint32_t size;
} Stream;

SDL_Window *gt_window(void);

static SDL_GPUDevice *device;
static SDL_Window *window;
static bool video_started;
static SDL_GPUCommandBuffer *commands;
static SDL_GPUTexture *output;
static bool output_owned;
static int output_width;
static int output_height;
static SDL_GPURenderPass *render;

static bool report(const char *message) {
  SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "%s: %s", message, SDL_GetError());
  return false;
}

static uint64_t handle_of(void *pointer) {
  return (uint64_t)(uintptr_t)pointer;
}

static uint64_t text_give(const char *text, uint8_t *target, size_t size) {
  size_t length = text ? SDL_strlen(text) : 0;
  if (length > size) length = size;
  if (length > 0) SDL_memcpy(target, text, length);
  return length;
}

int32_t gg_init(int32_t windowed, int32_t debug) {
  if (!windowed) {
    SDL_SetHint(SDL_HINT_MAC_BACKGROUND_APP, "1");
#ifdef __linux__
    SDL_SetHint(SDL_HINT_VIDEO_DRIVER, "offscreen");
#endif
  }
  if (!SDL_InitSubSystem(SDL_INIT_VIDEO)) return report("Cannot start the SDL video system");
  video_started = true;
  SDL_PropertiesID properties = SDL_CreateProperties();
  SDL_GPUVulkanOptions vulkan = {.vulkan_api_version = VULKAN_1_1};
  SDL_SetBooleanProperty(properties, SDL_PROP_GPU_DEVICE_CREATE_DEBUGMODE_BOOLEAN, debug != 0);
  SDL_SetBooleanProperty(properties, SHADER_PROPERTY, true);
  SDL_SetPointerProperty(properties, SDL_PROP_GPU_DEVICE_CREATE_VULKAN_OPTIONS_POINTER, &vulkan);
  device = SDL_CreateGPUDeviceWithProperties(properties);
  SDL_DestroyProperties(properties);
  if (device == NULL) return report("Cannot create the GPU device");
  if (windowed) {
    if (gt_window() == NULL || !SDL_ClaimWindowForGPUDevice(device, gt_window())) {
      return report("Cannot connect the GPU and the window");
    }
    window = gt_window();
  }
  return true;
}

void gg_wait(void) {
  if (device != NULL && !SDL_WaitForGPUIdle(device)) (void)report("Cannot wait for the GPU");
}

void gg_destroy(void) {
  if (device != NULL) {
    gg_wait();
    if (window != NULL) SDL_ReleaseWindowFromGPUDevice(device, window);
    SDL_DestroyGPUDevice(device);
  }
  if (video_started) SDL_QuitSubSystem(SDL_INIT_VIDEO);
  device = NULL;
  window = NULL;
  video_started = false;
  commands = NULL;
  output = NULL;
  render = NULL;
}

uint64_t gg_name(uint8_t *target, size_t size) {
  if (device == NULL) return 0;
  return text_give(SDL_GetStringProperty(SDL_GetGPUDeviceProperties(device), SDL_PROP_GPU_DEVICE_NAME_STRING, "unknown"),
                   target, size);
}

uint64_t gg_driver(uint8_t *target, size_t size) {
  if (device == NULL) return 0;
  char text[TEXT_SIZE];
  SDL_PropertiesID properties = SDL_GetGPUDeviceProperties(device);
  SDL_snprintf(text, sizeof text, "%s %s %s", SDL_GetGPUDeviceDriver(device),
               SDL_GetStringProperty(properties, SDL_PROP_GPU_DEVICE_DRIVER_NAME_STRING, ""),
               SDL_GetStringProperty(properties, SDL_PROP_GPU_DEVICE_DRIVER_VERSION_STRING, ""));
  size_t length = SDL_strlen(text);
  while (length > 0 && text[length - 1] == ' ') {
    length -= 1;
    text[length] = '\0';
  }
  return text_give(text, target, size);
}

uint64_t gg_texture_create(int32_t width, int32_t height, int32_t sampled, int32_t target) {
  SDL_GPUTextureUsageFlags usage = 0;
  if (sampled) usage |= SDL_GPU_TEXTUREUSAGE_SAMPLER;
  if (target) usage |= SDL_GPU_TEXTUREUSAGE_COLOR_TARGET;
  const SDL_GPUTextureCreateInfo info = {
      .type = SDL_GPU_TEXTURETYPE_2D,
      .format = PICTURE_FORMAT,
      .usage = usage,
      .width = (uint32_t)width,
      .height = (uint32_t)height,
      .layer_count_or_depth = 1,
      .num_levels = 1,
  };
  SDL_GPUTexture *texture = SDL_CreateGPUTexture(device, &info);
  if (texture == NULL) (void)report("Cannot create a texture");
  return handle_of(texture);
}

void gg_texture_release(uint64_t texture) {
  if (device != NULL) SDL_ReleaseGPUTexture(device, (SDL_GPUTexture *)(uintptr_t)texture);
}

static SDL_GPUTransferBuffer *transfer_create(SDL_GPUTransferBufferUsage usage, uint32_t size) {
  const SDL_GPUTransferBufferCreateInfo info = {.usage = usage, .size = size};
  SDL_GPUTransferBuffer *buffer = SDL_CreateGPUTransferBuffer(device, &info);
  if (buffer == NULL) (void)report("Cannot create a transfer buffer");
  return buffer;
}

int32_t gg_texture_upload(uint64_t texture, int32_t width, int32_t height, const uint8_t *pixels, size_t size) {
  if (width <= 0 || height <= 0 || size != (size_t)width * (size_t)height * 4) return false;
  SDL_GPUTransferBuffer *buffer = transfer_create(SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD, (uint32_t)size);
  if (buffer == NULL) return false;
  bool copied = false;
  void *mapped = SDL_MapGPUTransferBuffer(device, buffer, false);
  if (mapped == NULL) {
    (void)report("Cannot map the texture");
  } else {
    SDL_memcpy(mapped, pixels, size);
    SDL_UnmapGPUTransferBuffer(device, buffer);
    SDL_GPUCommandBuffer *upload = SDL_AcquireGPUCommandBuffer(device);
    if (upload == NULL) {
      (void)report("Cannot create a command buffer");
    } else {
      const SDL_GPUTextureTransferInfo source = {.transfer_buffer = buffer};
      const SDL_GPUTextureRegion region = {
          .texture = (SDL_GPUTexture *)(uintptr_t)texture, .w = (uint32_t)width, .h = (uint32_t)height, .d = 1};
      SDL_GPUCopyPass *pass = SDL_BeginGPUCopyPass(upload);
      SDL_UploadToGPUTexture(pass, &source, &region, false);
      SDL_EndGPUCopyPass(pass);
      copied = SDL_SubmitGPUCommandBuffer(upload) || report("Cannot submit the frame");
    }
  }
  SDL_ReleaseGPUTransferBuffer(device, buffer);
  return copied;
}

uint64_t gg_sampler_create(void) {
  const SDL_GPUSamplerCreateInfo info = {
      .min_filter = SDL_GPU_FILTER_NEAREST,
      .mag_filter = SDL_GPU_FILTER_NEAREST,
      .mipmap_mode = SDL_GPU_SAMPLERMIPMAPMODE_NEAREST,
      .address_mode_u = SDL_GPU_SAMPLERADDRESSMODE_CLAMP_TO_EDGE,
      .address_mode_v = SDL_GPU_SAMPLERADDRESSMODE_CLAMP_TO_EDGE,
      .address_mode_w = SDL_GPU_SAMPLERADDRESSMODE_CLAMP_TO_EDGE,
  };
  SDL_GPUSampler *sampler = SDL_CreateGPUSampler(device, &info);
  if (sampler == NULL) (void)report("Cannot create the sampler");
  return handle_of(sampler);
}

void gg_sampler_release(uint64_t sampler) {
  if (device != NULL) SDL_ReleaseGPUSampler(device, (SDL_GPUSampler *)(uintptr_t)sampler);
}

void gg_stream_release(uint64_t handle) {
  Stream *stream = (Stream *)(uintptr_t)handle;
  if (stream == NULL) return;
  if (device != NULL) {
    SDL_ReleaseGPUBuffer(device, stream->buffer);
    SDL_ReleaseGPUTransferBuffer(device, stream->transfer);
  }
  SDL_free(stream);
}

uint64_t gg_stream_create(uint32_t size) {
  Stream *stream = SDL_calloc(1, sizeof *stream);
  if (stream == NULL) return 0;
  stream->size = size;
  stream->transfer = transfer_create(SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD, size);
  const SDL_GPUBufferCreateInfo info = {.usage = SDL_GPU_BUFFERUSAGE_VERTEX, .size = size};
  stream->buffer = stream->transfer != NULL ? SDL_CreateGPUBuffer(device, &info) : NULL;
  if (stream->buffer == NULL) {
    (void)report("Cannot create a buffer");
    gg_stream_release(handle_of(stream));
    return 0;
  }
  return handle_of(stream);
}

int32_t gg_stream_upload(uint64_t handle, const float *data, size_t count) {
  Stream *stream = (Stream *)(uintptr_t)handle;
  size_t size = count * sizeof(float);
  if (commands == NULL || render != NULL || size > stream->size) return false;
  void *mapped = SDL_MapGPUTransferBuffer(device, stream->transfer, true);
  if (mapped == NULL) return report("Cannot map a buffer");
  SDL_memcpy(mapped, data, size);
  SDL_UnmapGPUTransferBuffer(device, stream->transfer);
  const SDL_GPUTransferBufferLocation source = {.transfer_buffer = stream->transfer};
  const SDL_GPUBufferRegion region = {.buffer = stream->buffer, .size = (uint32_t)size};
  SDL_GPUCopyPass *pass = SDL_BeginGPUCopyPass(commands);
  SDL_UploadToGPUBuffer(pass, &source, &region, true);
  SDL_EndGPUCopyPass(pass);
  return true;
}

static SDL_GPUShader *create_shader(const uint8_t *code, size_t size, const char *entry, SDL_GPUShaderStage stage,
                                    uint32_t samplers, uint32_t uniform_buffers) {
  const SDL_GPUShaderCreateInfo info = {
      .code = code,
      .code_size = size,
      .entrypoint = entry,
      .format = SHADER_FORMAT,
      .stage = stage,
      .num_samplers = samplers,
      .num_uniform_buffers = uniform_buffers,
  };
  SDL_GPUShader *created = SDL_CreateGPUShader(device, &info);
  if (created == NULL) (void)report("Cannot create a shader");
  return created;
}

uint64_t gg_pipeline_create(const uint8_t *vertex, size_t vertex_size, const uint8_t *fragment, size_t fragment_size,
                            uint32_t vertex_uniforms, uint32_t fragment_samplers, uint32_t fragment_uniforms,
                            const uint32_t *floats, size_t attribute_count, int32_t blend) {
  if (attribute_count > MAX_ATTRIBUTES) return 0;
  SDL_GPUVertexAttribute attributes[MAX_ATTRIBUTES];
  uint32_t offset = 0;
  for (size_t index = 0; index < attribute_count; index++) {
    if (floats[index] < 1 || floats[index] > 4) return 0;
    attributes[index] = (SDL_GPUVertexAttribute){
        .location = (uint32_t)index,
        .format = (SDL_GPUVertexElementFormat)(SDL_GPU_VERTEXELEMENTFORMAT_FLOAT + floats[index] - 1),
        .offset = offset,
    };
    offset += floats[index] * (uint32_t)sizeof(float);
  }
  const SDL_GPUVertexBufferDescription buffer = {.pitch = offset, .input_rate = SDL_GPU_VERTEXINPUTRATE_VERTEX};
  SDL_GPUColorTargetDescription target = {.format = PICTURE_FORMAT};
  if (blend) {
    target.blend_state = (SDL_GPUColorTargetBlendState){
        .enable_blend = true,
        .src_color_blendfactor = SDL_GPU_BLENDFACTOR_SRC_ALPHA,
        .dst_color_blendfactor = SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_ALPHA,
        .color_blend_op = SDL_GPU_BLENDOP_ADD,
        .src_alpha_blendfactor = SDL_GPU_BLENDFACTOR_ONE,
        .dst_alpha_blendfactor = SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_ALPHA,
        .alpha_blend_op = SDL_GPU_BLENDOP_ADD,
    };
  }
  SDL_GPUGraphicsPipelineCreateInfo info = {
      .vertex_input_state =
          {
              .vertex_buffer_descriptions = &buffer,
              .num_vertex_buffers = 1,
              .vertex_attributes = attributes,
              .num_vertex_attributes = (uint32_t)attribute_count,
          },
      .primitive_type = SDL_GPU_PRIMITIVETYPE_TRIANGLELIST,
      .target_info = {.color_target_descriptions = &target, .num_color_targets = 1},
  };
  SDL_GPUGraphicsPipeline *pipeline = NULL;
  info.vertex_shader = create_shader(vertex, vertex_size, "vertex_main", SDL_GPU_SHADERSTAGE_VERTEX, 0, vertex_uniforms);
  info.fragment_shader = create_shader(fragment, fragment_size, "fragment_main", SDL_GPU_SHADERSTAGE_FRAGMENT,
                                       fragment_samplers, fragment_uniforms);
  if (info.vertex_shader != NULL && info.fragment_shader != NULL) {
    pipeline = SDL_CreateGPUGraphicsPipeline(device, &info);
    if (pipeline == NULL) (void)report("Cannot create a pipeline");
  }
  SDL_ReleaseGPUShader(device, info.vertex_shader);
  SDL_ReleaseGPUShader(device, info.fragment_shader);
  return handle_of(pipeline);
}

void gg_pipeline_release(uint64_t pipeline) {
  if (device != NULL) SDL_ReleaseGPUGraphicsPipeline(device, (SDL_GPUGraphicsPipeline *)(uintptr_t)pipeline);
}

int32_t gg_window_begin(int32_t *width, int32_t *height) {
  *width = 0;
  *height = 0;
  if (window == NULL || commands != NULL) return TARGET_FAILED;
  commands = SDL_AcquireGPUCommandBuffer(device);
  if (commands == NULL) {
    (void)report("Cannot create a command buffer");
    return TARGET_FAILED;
  }
  uint32_t w = 0;
  uint32_t h = 0;
  output = NULL;
  output_owned = false;
  bool acquired = SDL_WaitAndAcquireGPUSwapchainTexture(commands, window, &output, &w, &h);
  if (!acquired) (void)report("Cannot get a window picture");
  if (!acquired || output == NULL) {
    bool submitted = SDL_SubmitGPUCommandBuffer(commands);
    commands = NULL;
    return acquired && submitted ? TARGET_SKIPPED : TARGET_FAILED;
  }
  output_width = (int)w;
  output_height = (int)h;
  *width = output_width;
  *height = output_height;
  return TARGET_READY;
}

int32_t gg_window_end(void) {
  if (commands == NULL) return false;
  bool submitted = SDL_SubmitGPUCommandBuffer(commands) || report("Cannot submit the frame");
  commands = NULL;
  output = NULL;
  return submitted;
}

int32_t gg_capture_begin(int32_t width, int32_t height) {
  if (device == NULL || commands != NULL) return false;
  output = (SDL_GPUTexture *)(uintptr_t)gg_texture_create(width, height, false, true);
  if (output == NULL) return false;
  output_owned = true;
  output_width = width;
  output_height = height;
  commands = SDL_AcquireGPUCommandBuffer(device);
  if (commands == NULL) {
    SDL_ReleaseGPUTexture(device, output);
    output = NULL;
    return report("Cannot create a command buffer");
  }
  return true;
}

int32_t gg_capture_end(uint8_t *pixels, size_t size) {
  if (commands == NULL || !output_owned) return false;
  bool read = false;
  uint32_t bytes = (uint32_t)output_width * (uint32_t)output_height * 4;
  SDL_GPUTransferBuffer *download = transfer_create(SDL_GPU_TRANSFERBUFFERUSAGE_DOWNLOAD, bytes);
  if (download != NULL) {
    SDL_GPUCopyPass *pass = SDL_BeginGPUCopyPass(commands);
    const SDL_GPUTextureRegion region = {.texture = output, .w = (uint32_t)output_width, .h = (uint32_t)output_height, .d = 1};
    const SDL_GPUTextureTransferInfo transfer = {.transfer_buffer = download};
    SDL_DownloadFromGPUTexture(pass, &region, &transfer);
    SDL_EndGPUCopyPass(pass);
  }
  SDL_GPUFence *fence = SDL_SubmitGPUCommandBufferAndAcquireFence(commands);
  commands = NULL;
  bool complete = false;
  if (fence == NULL) {
    (void)report("Cannot submit the frame");
  } else {
    complete = SDL_WaitForGPUFences(device, true, &fence, 1) || report("The GPU did not complete the frame");
    SDL_ReleaseGPUFence(device, fence);
  }
  if (complete && download != NULL && size == bytes) {
    const void *mapped = SDL_MapGPUTransferBuffer(device, download, false);
    if (mapped == NULL) {
      (void)report("Cannot read the picture");
    } else {
      SDL_memcpy(pixels, mapped, bytes);
      SDL_UnmapGPUTransferBuffer(device, download);
      read = true;
    }
  }
  SDL_ReleaseGPUTransferBuffer(device, download);
  SDL_ReleaseGPUTexture(device, output);
  output = NULL;
  output_owned = false;
  return read;
}

void gg_show(uint64_t picture, int32_t source_x, int32_t source_y, int32_t source_width, int32_t source_height,
             int32_t output_x, int32_t output_y, int32_t target_width, int32_t target_height, float red, float green,
             float blue) {
  if (commands == NULL || output == NULL || render != NULL) return;
  const SDL_GPUBlitInfo info = {
      .source = {.texture = (SDL_GPUTexture *)(uintptr_t)picture,
                 .x = (uint32_t)source_x,
                 .y = (uint32_t)source_y,
                 .w = (uint32_t)source_width,
                 .h = (uint32_t)source_height},
      .destination = {.texture = output,
                      .x = (uint32_t)output_x,
                      .y = (uint32_t)output_y,
                      .w = (uint32_t)target_width,
                      .h = (uint32_t)target_height},
      .load_op = SDL_GPU_LOADOP_CLEAR,
      .clear_color = {red, green, blue, 1.0f},
      .filter = SDL_GPU_FILTER_NEAREST,
  };
  SDL_BlitGPUTexture(commands, &info);
}

int32_t gg_pass_begin(uint64_t texture, float red, float green, float blue, float alpha, int32_t clear) {
  if (commands == NULL || render != NULL) return false;
  const SDL_GPUColorTargetInfo target = {
      .texture = (SDL_GPUTexture *)(uintptr_t)texture,
      .clear_color = {red, green, blue, alpha},
      .load_op = clear ? SDL_GPU_LOADOP_CLEAR : SDL_GPU_LOADOP_LOAD,
      .store_op = SDL_GPU_STOREOP_STORE,
      .cycle = clear != 0,
  };
  render = SDL_BeginGPURenderPass(commands, &target, 1, NULL);
  return render != NULL;
}

void gg_push_vertex_uniform(uint32_t slot, const float *data, size_t count) {
  if (commands != NULL) SDL_PushGPUVertexUniformData(commands, slot, data, (uint32_t)(count * sizeof(float)));
}

void gg_push_fragment_uniform(uint32_t slot, const float *data, size_t count) {
  if (commands != NULL) SDL_PushGPUFragmentUniformData(commands, slot, data, (uint32_t)(count * sizeof(float)));
}

void gg_draw(uint64_t pipeline, uint64_t vertices, const uint64_t *textures, size_t texture_count, uint64_t sampler,
             uint32_t first, uint32_t count) {
  if (render == NULL || count == 0 || texture_count > MAX_TEXTURES) return;
  const SDL_GPUBufferBinding binding = {.buffer = ((Stream *)(uintptr_t)vertices)->buffer};
  SDL_BindGPUGraphicsPipeline(render, (SDL_GPUGraphicsPipeline *)(uintptr_t)pipeline);
  SDL_BindGPUVertexBuffers(render, 0, &binding, 1);
  SDL_GPUTextureSamplerBinding sampled[MAX_TEXTURES];
  for (size_t index = 0; index < texture_count; index++) {
    sampled[index] = (SDL_GPUTextureSamplerBinding){.texture = (SDL_GPUTexture *)(uintptr_t)textures[index],
                                                    .sampler = (SDL_GPUSampler *)(uintptr_t)sampler};
  }
  if (texture_count > 0) SDL_BindGPUFragmentSamplers(render, 0, sampled, (uint32_t)texture_count);
  SDL_DrawGPUPrimitives(render, count, 1, first, 0);
}

void gg_pass_end(void) {
  if (render != NULL) SDL_EndGPURenderPass(render);
  render = NULL;
}
