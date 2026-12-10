/* LD_PRELOAD probe for EGL and GLX presents.
 *
 * It interposes the three swap entry points and also eglGetProcAddress /
 * glXGetProcAddressARB, because many toolkits resolve swap functions through
 * the loader instead of linking them.
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stddef.h>
#include <string.h>

#include "systeminfoprobe_core.h"

#define EXPORT __attribute__((visibility("default")))

typedef void *EGLDisplay;
typedef void *EGLSurface;
typedef unsigned int EGLBoolean;
typedef int EGLint;
typedef void *XDisplay;
typedef unsigned long GLXDrawable;
typedef void (*EGLProc)(void);

typedef EGLBoolean (*PFN_eglSwapBuffers)(EGLDisplay, EGLSurface);
typedef EGLBoolean (*PFN_eglSwapBuffersWithDamage)(EGLDisplay, EGLSurface,
                                                  const EGLint *, EGLint);
typedef void (*PFN_glXSwapBuffers)(XDisplay *, GLXDrawable);
typedef EGLProc (*PFN_eglGetProcAddress)(const char *);
typedef EGLProc (*PFN_glXGetProcAddressARB)(const unsigned char *);

static PFN_eglSwapBuffers real_egl_swap = NULL;
static PFN_eglSwapBuffersWithDamage real_egl_swap_damage_ext = NULL;
static PFN_eglSwapBuffersWithDamage real_egl_swap_damage_khr = NULL;
static PFN_glXSwapBuffers real_glx_swap = NULL;
static PFN_eglGetProcAddress real_egl_gpa = NULL;
static PFN_glXGetProcAddressARB real_glx_gpa = NULL;

static void *resolve(void **slot, const char *name) {
  if (!*slot) *slot = dlsym(RTLD_NEXT, name);
  return *slot;
}

// Forward a swap without counting it again, for the damage entry points that
// fall back to eglSwapBuffers.
static EGLBoolean call_egl_swap(EGLDisplay display, EGLSurface surface) {
  PFN_eglSwapBuffers next =
      (PFN_eglSwapBuffers)resolve((void **)&real_egl_swap, "eglSwapBuffers");
  return next ? next(display, surface) : 0;
}

__attribute__((constructor)) static void systeminfoprobe_gl_init(void) {
  fps_probe_init("opengl", FPS_PROBE_API_GL);
}

EXPORT EGLBoolean eglSwapBuffers(EGLDisplay display, EGLSurface surface) {
  fps_probe_record();
  PFN_eglSwapBuffers next = (PFN_eglSwapBuffers)resolve((void **)&real_egl_swap,
                                                        "eglSwapBuffers");
  if (!next) return 0;
  return next(display, surface);
}

EXPORT EGLBoolean eglSwapBuffersWithDamageEXT(EGLDisplay display,
                                              EGLSurface surface,
                                              const EGLint *rects,
                                              EGLint count) {
  fps_probe_record();
  PFN_eglSwapBuffersWithDamage next =
      (PFN_eglSwapBuffersWithDamage)resolve((void **)&real_egl_swap_damage_ext,
                                            "eglSwapBuffersWithDamageEXT");
  if (!next) return call_egl_swap(display, surface);
  return next(display, surface, rects, count);
}

EXPORT EGLBoolean eglSwapBuffersWithDamageKHR(EGLDisplay display,
                                              EGLSurface surface,
                                              const EGLint *rects,
                                              EGLint count) {
  fps_probe_record();
  PFN_eglSwapBuffersWithDamage next =
      (PFN_eglSwapBuffersWithDamage)resolve((void **)&real_egl_swap_damage_khr,
                                            "eglSwapBuffersWithDamageKHR");
  if (!next) return call_egl_swap(display, surface);
  return next(display, surface, rects, count);
}

EXPORT void glXSwapBuffers(XDisplay *display, GLXDrawable drawable) {
  fps_probe_record();
  PFN_glXSwapBuffers next =
      (PFN_glXSwapBuffers)resolve((void **)&real_glx_swap, "glXSwapBuffers");
  if (next) next(display, drawable);
}

EXPORT EGLProc eglGetProcAddress(const char *name) {
  if (name) {
    if (!strcmp(name, "eglSwapBuffers")) return (EGLProc)eglSwapBuffers;
    if (!strcmp(name, "eglSwapBuffersWithDamageEXT"))
      return (EGLProc)eglSwapBuffersWithDamageEXT;
    if (!strcmp(name, "eglSwapBuffersWithDamageKHR"))
      return (EGLProc)eglSwapBuffersWithDamageKHR;
  }
  PFN_eglGetProcAddress next =
      (PFN_eglGetProcAddress)resolve((void **)&real_egl_gpa, "eglGetProcAddress");
  return next ? next(name) : NULL;
}

EXPORT EGLProc glXGetProcAddressARB(const unsigned char *name) {
  if (name && !strcmp((const char *)name, "glXSwapBuffers"))
    return (EGLProc)glXSwapBuffers;
  PFN_glXGetProcAddressARB next =
      (PFN_glXGetProcAddressARB)resolve((void **)&real_glx_gpa, "glXGetProcAddressARB");
  return next ? next(name) : NULL;
}
