/* Shared-memory frame counter written by the OpenGL and Vulkan probes. */
#ifndef FPSPROBE_CORE_H
#define FPSPROBE_CORE_H

#include <stddef.h>
#include <stdint.h>

#define FPS_PROBE_RING 512
#define FPS_PROBE_VERSION 1
#define FPS_PROBE_API_GL 1
#define FPS_PROBE_API_VK 2

typedef struct {
  char magic[8];                 /* "FPSPROBE" */
  uint32_t version;
  uint32_t api;
  int32_t pid;
  uint32_t ring_size;
  uint64_t start_ns;
  uint64_t seq;                  /* seqlock: odd while a frame is written */
  uint64_t total_frames;
  uint64_t timestamps[FPS_PROBE_RING];
  uint32_t index;
  uint32_t reserved;
  char api_name[16];
} fps_probe_shm;

_Static_assert(sizeof(fps_probe_shm) == 4168, "fps_probe_shm layout changed");

void fps_probe_init(const char *api_name, uint32_t api);
void fps_probe_record(void);

#endif
