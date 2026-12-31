#pragma once

#include <stdlib.h>

#define MA_ENABLE_ONLY_SPECIFIC_BACKENDS
#define MA_ENABLE_NULL
#define MA_NO_ENCODING
#define MA_NO_GENERATION
#define MA_NO_RUNTIME_LINKING
#define MA_ASSERT(condition) ((condition) ? (void)0 : abort())
#include <miniaudio.h>
