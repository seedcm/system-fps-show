/* A per-process, lock-free-enough frame timestamp ring in /dev/shm.
 *
 * One writer: the process that presents frames. Readers (the daemon) verify
 * the seqlock twice before trusting a snapshot. Each call costs a
 * clock_gettime() and a few stores, so it is safe to call on every frame.
 */
#define _GNU_SOURCE
#include "systeminfoprobe_core.h"

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

static fps_probe_shm *g_shm = NULL;
static int g_fd = -1;
static pid_t g_pid = 0;
static char g_api_name[16] = "unknown";
static uint32_t g_api = 0;

static uint64_t monotonic_ns(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (uint64_t)ts.tv_sec * 1000000000ull + (uint64_t)ts.tv_nsec;
}

static const char *shm_dir(void) {
  const char *dir = getenv("SYSTEM_INFO_SHM_DIR");
  if (dir && *dir) return dir;
  return "/dev/shm/system-info";
}

static void close_mapping(void) {
  if (g_shm) {
    munmap(g_shm, sizeof(fps_probe_shm));
    g_shm = NULL;
  }
  if (g_fd >= 0) {
    close(g_fd);
    g_fd = -1;
  }
}

void fps_probe_init(const char *api_name, uint32_t api) {
  if (g_shm) return;
  g_api = api;
  if (api_name) {
    strncpy(g_api_name, api_name, sizeof(g_api_name) - 1);
    g_api_name[sizeof(g_api_name) - 1] = '\0';
  }

  const char *dir = shm_dir();
  if (mkdir(dir, 0700) != 0 && errno != EEXIST) return;

  char path[PATH_MAX];
  g_pid = getpid();
  int written = snprintf(path, sizeof(path), "%s/%d-%s.bin", dir, (int)g_pid, g_api_name);
  if (written <= 0 || written >= (int)sizeof(path)) return;

  int fd = open(path, O_RDWR | O_CREAT | O_CLOEXEC, 0600);
  if (fd < 0) return;
  if (ftruncate(fd, (off_t)sizeof(fps_probe_shm)) != 0) {
    close(fd);
    return;
  }
  void *mapping = mmap(NULL, sizeof(fps_probe_shm), PROT_READ | PROT_WRITE,
                       MAP_SHARED, fd, 0);
  if (mapping == MAP_FAILED) {
    close(fd);
    return;
  }
  fps_probe_shm *shm = (fps_probe_shm *)mapping;
  memset(shm, 0, sizeof(*shm));
  memcpy(shm->magic, "SYSINFOP", 8);
  shm->version = FPS_PROBE_VERSION;
  shm->api = api;
  shm->pid = (int32_t)g_pid;
  shm->ring_size = FPS_PROBE_RING;
  shm->start_ns = monotonic_ns();
  shm->index = 0;
  strncpy(shm->api_name, g_api_name, sizeof(shm->api_name) - 1);

  g_shm = shm;
  g_fd = fd;
}

void fps_probe_record(void) {
  if (!g_shm) return;
  /* A fork inherits the parent's mapping; move the child to its own file so
   * the daemon attributes frames to the pid that actually presents them. */
  if (getpid() != g_pid) {
    close_mapping();
    fps_probe_init(g_api_name, g_api);
    if (!g_shm) return;
  }

  fps_probe_shm *shm = g_shm;
  uint64_t seq = __atomic_load_n(&shm->seq, __ATOMIC_RELAXED);
  __atomic_store_n(&shm->seq, seq + 1, __ATOMIC_RELEASE);
  __atomic_thread_fence(__ATOMIC_SEQ_CST);

  uint64_t now = monotonic_ns();
  uint32_t index = shm->index;
  shm->timestamps[index % FPS_PROBE_RING] = now;
  shm->index = index + 1;
  shm->total_frames++;

  __atomic_store_n(&shm->seq, seq + 2, __ATOMIC_RELEASE);
}
