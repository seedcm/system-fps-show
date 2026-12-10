/* A Vulkan layer that counts vkQueuePresentKHR calls.
 *
 * Loaded through VK_LAYER_PATH + VK_INSTANCE_LAYERS (see system-info-launch), so it
 * only lives in processes that asked for it. Present is counted at the top of
 * the chain and then forwarded to the next layer / the driver.
 */
#define _GNU_SOURCE
#include <stddef.h>
#include <string.h>

#include "systeminfoprobe_core.h"
#include "vk_min.h"

#define MAX_DEVICES 16
#define MAX_QUEUES 128

typedef struct {
  int used;
  VkDevice device;
  PFN_vkQueuePresentKHR present;
  PFN_vkGetDeviceQueue get_queue;
  PFN_vkGetDeviceQueue2 get_queue2;
  PFN_vkDestroyDevice destroy;
  PFN_vkGetDeviceProcAddr get_device_proc;
} DeviceSlot;

typedef struct {
  VkQueue queue;
  int slot;
} QueueSlot;

static DeviceSlot g_devices[MAX_DEVICES];
static QueueSlot g_queues[MAX_QUEUES];
static volatile int g_lock = 0;
static int g_last_slot = -1;

static PFN_vkGetInstanceProcAddr g_next_gipa = NULL;
static PFN_vkGetDeviceProcAddr g_next_gdpa = NULL;
static VkInstance g_instance = NULL;

__attribute__((constructor)) static void systeminfoprobe_vk_init(void) {
  fps_probe_init("vulkan", FPS_PROBE_API_VK);
}

typedef struct {
  int32_t sType;
  const void *pNext;
} ChainNode;

typedef struct {
  int32_t sType;
  const void *pNext;
} CreateInfoPrefix;

static void lock(void) {
  while (__atomic_test_and_set(&g_lock, __ATOMIC_ACQUIRE)) {
  }
}

static void unlock(void) { __atomic_clear(&g_lock, __ATOMIC_RELEASE); }

static VkLayerInstanceCreateInfo *find_instance_link(const void *pNext) {
  const ChainNode *node = (const ChainNode *)pNext;
  while (node) {
    if (node->sType == VK_STRUCTURE_TYPE_LOADER_INSTANCE_CREATE_INFO) {
      VkLayerInstanceCreateInfo *info = (VkLayerInstanceCreateInfo *)node;
      if (info->function == VK_LAYER_LINK_INFO && info->u.pLayerInfo)
        return info;
    }
    node = (const ChainNode *)node->pNext;
  }
  return NULL;
}

static VkLayerDeviceCreateInfo *find_device_link(const void *pNext) {
  const ChainNode *node = (const ChainNode *)pNext;
  while (node) {
    if (node->sType == VK_STRUCTURE_TYPE_LOADER_DEVICE_CREATE_INFO) {
      VkLayerDeviceCreateInfo *info = (VkLayerDeviceCreateInfo *)node;
      if (info->function == VK_LAYER_LINK_INFO && info->u.pLayerInfo)
        return info;
    }
    node = (const ChainNode *)node->pNext;
  }
  return NULL;
}

static int find_device_index(VkDevice device) {
  for (int index = 0; index < MAX_DEVICES; index++) {
    if (g_devices[index].used && g_devices[index].device == device) return index;
  }
  return -1;
}

static int find_queue_index(VkQueue queue) {
  for (int index = 0; index < MAX_QUEUES; index++) {
    if (g_queues[index].queue == queue) return index;
  }
  return -1;
}

static int add_device(VkDevice device) {
  lock();
  int slot = find_device_index(device);
  if (slot < 0) {
    for (int index = 0; index < MAX_DEVICES; index++) {
      if (!g_devices[index].used) {
        slot = index;
        break;
      }
    }
    if (slot >= 0) {
      memset(&g_devices[slot], 0, sizeof(g_devices[slot]));
      g_devices[slot].used = 1;
      g_devices[slot].device = device;
    }
  }
  if (slot >= 0) g_last_slot = slot;
  unlock();
  return slot;
}

static void remove_device(VkDevice device) {
  lock();
  int slot = find_device_index(device);
  if (slot >= 0) {
    for (int index = 0; index < MAX_QUEUES; index++) {
      if (g_queues[index].slot == slot) {
        g_queues[index].queue = NULL;
        g_queues[index].slot = -1;
      }
    }
    memset(&g_devices[slot], 0, sizeof(g_devices[slot]));
    if (g_last_slot == slot) g_last_slot = -1;
  }
  unlock();
}

static void map_queue(VkQueue queue, int slot) {
  if (!queue || slot < 0) return;
  lock();
  int existing = find_queue_index(queue);
  if (existing < 0) {
    for (int index = 0; index < MAX_QUEUES; index++) {
      if (!g_queues[index].queue) {
        existing = index;
        break;
      }
    }
  }
  if (existing >= 0) {
    g_queues[existing].queue = queue;
    g_queues[existing].slot = slot;
  }
  unlock();
}

static PFN_vkQueuePresentKHR next_present(VkQueue queue) {
  PFN_vkQueuePresentKHR present = NULL;
  lock();
  int queue_index = find_queue_index(queue);
  int slot = queue_index >= 0 ? g_queues[queue_index].slot : g_last_slot;
  if (slot >= 0) present = g_devices[slot].present;
  unlock();
  return present;
}

static PFN_vkGetDeviceQueue next_get_queue(VkDevice device) {
  PFN_vkGetDeviceQueue function = NULL;
  lock();
  int slot = find_device_index(device);
  if (slot >= 0) function = g_devices[slot].get_queue;
  unlock();
  return function;
}

static PFN_vkGetDeviceQueue2 next_get_queue2(VkDevice device) {
  PFN_vkGetDeviceQueue2 function = NULL;
  lock();
  int slot = find_device_index(device);
  if (slot >= 0) function = g_devices[slot].get_queue2;
  unlock();
  return function;
}

static PFN_vkDestroyDevice next_destroy_device(VkDevice device) {
  PFN_vkDestroyDevice function = NULL;
  lock();
  int slot = find_device_index(device);
  if (slot >= 0) function = g_devices[slot].destroy;
  unlock();
  return function;
}

static int device_slot(VkDevice device) {
  int slot = -1;
  lock();
  slot = find_device_index(device);
  unlock();
  return slot;
}

/* ------------------------------------------------------------------ */
/* Layer entry points                                                  */
/* ------------------------------------------------------------------ */

static VkResult VKAPI_CALL layer_create_instance(
    const void *pCreateInfo, const VkAllocationCallbacks *pAllocator,
    VkInstance *pInstance);

static VkResult VKAPI_CALL layer_create_device(
    VkPhysicalDevice physicalDevice, const void *pCreateInfo,
    const VkAllocationCallbacks *pAllocator, VkDevice *pDevice);

static PFN_vkVoidFunction VKAPI_CALL
layer_get_instance_proc_addr(VkInstance instance, const char *name);

static PFN_vkVoidFunction VKAPI_CALL
layer_get_device_proc_addr(VkDevice device, const char *name);

static VkResult VKAPI_CALL layer_queue_present(
    VkQueue queue, const void *pPresentInfo) {
  fps_probe_record();
  PFN_vkQueuePresentKHR present = next_present(queue);
  if (present) return present(queue, pPresentInfo);
  return VK_SUCCESS;
}

static void VKAPI_CALL layer_get_device_queue(
    VkDevice device, uint32_t queueFamilyIndex, uint32_t queueIndex,
    VkQueue *pQueue) {
  PFN_vkGetDeviceQueue function = next_get_queue(device);
  if (!function && g_next_gdpa)
    function = (PFN_vkGetDeviceQueue)g_next_gdpa(device, "vkGetDeviceQueue");
  if (!function) return;
  function(device, queueFamilyIndex, queueIndex, pQueue);
  if (pQueue && *pQueue) map_queue(*pQueue, device_slot(device));
}

static void VKAPI_CALL layer_get_device_queue2(
    VkDevice device, const void *pQueueInfo, VkQueue *pQueue) {
  PFN_vkGetDeviceQueue2 function = next_get_queue2(device);
  if (!function && g_next_gdpa)
    function = (PFN_vkGetDeviceQueue2)g_next_gdpa(device, "vkGetDeviceQueue2");
  if (!function) return;
  function(device, pQueueInfo, pQueue);
  if (pQueue && *pQueue) map_queue(*pQueue, device_slot(device));
}

static void VKAPI_CALL layer_destroy_device(
    VkDevice device, const VkAllocationCallbacks *pAllocator) {
  PFN_vkDestroyDevice function = next_destroy_device(device);
  remove_device(device);
  if (function) function(device, pAllocator);
}

static PFN_vkVoidFunction VKAPI_CALL
layer_get_device_proc_addr(VkDevice device, const char *name) {
  if (!name) return NULL;
  if (!strcmp(name, "vkQueuePresentKHR"))
    return (PFN_vkVoidFunction)layer_queue_present;
  if (!strcmp(name, "vkGetDeviceQueue"))
    return (PFN_vkVoidFunction)layer_get_device_queue;
  if (!strcmp(name, "vkGetDeviceQueue2"))
    return (PFN_vkVoidFunction)layer_get_device_queue2;
  if (!strcmp(name, "vkDestroyDevice"))
    return (PFN_vkVoidFunction)layer_destroy_device;
  if (!strcmp(name, "vkGetDeviceProcAddr"))
    return (PFN_vkVoidFunction)layer_get_device_proc_addr;

  PFN_vkGetDeviceProcAddr next = NULL;
  lock();
  int slot = find_device_index(device);
  if (slot >= 0) next = g_devices[slot].get_device_proc;
  unlock();
  if (!next) next = g_next_gdpa;
  return next ? next(device, name) : NULL;
}

static PFN_vkVoidFunction VKAPI_CALL
layer_get_instance_proc_addr(VkInstance instance, const char *name) {
  if (!name) return NULL;
  if (!strcmp(name, "vkCreateInstance"))
    return (PFN_vkVoidFunction)layer_create_instance;
  if (!strcmp(name, "vkCreateDevice"))
    return (PFN_vkVoidFunction)layer_create_device;
  if (!strcmp(name, "vkGetInstanceProcAddr"))
    return (PFN_vkVoidFunction)layer_get_instance_proc_addr;
  if (!strcmp(name, "vkGetDeviceProcAddr"))
    return (PFN_vkVoidFunction)layer_get_device_proc_addr;
  if (!strcmp(name, "vkQueuePresentKHR"))
    return (PFN_vkVoidFunction)layer_queue_present;
  if (!strcmp(name, "vkGetDeviceQueue"))
    return (PFN_vkVoidFunction)layer_get_device_queue;
  if (!strcmp(name, "vkGetDeviceQueue2"))
    return (PFN_vkVoidFunction)layer_get_device_queue2;
  if (!strcmp(name, "vkDestroyDevice"))
    return (PFN_vkVoidFunction)layer_destroy_device;
  return g_next_gipa ? g_next_gipa(instance, name) : NULL;
}

static VkResult VKAPI_CALL layer_create_instance(
    const void *pCreateInfo, const VkAllocationCallbacks *pAllocator,
    VkInstance *pInstance) {
  if (!pCreateInfo || !pInstance) return VK_ERROR_INITIALIZATION_FAILED;
  const CreateInfoPrefix *prefix = (const CreateInfoPrefix *)pCreateInfo;
  VkLayerInstanceCreateInfo *link = find_instance_link(prefix->pNext);
  if (!link) return VK_ERROR_INITIALIZATION_FAILED;

  g_next_gipa = link->u.pLayerInfo->pfnNextGetInstanceProcAddr;
  link->u.pLayerInfo = link->u.pLayerInfo->pNext;
  if (!g_next_gipa) return VK_ERROR_INITIALIZATION_FAILED;

  PFN_vkCreateInstance create =
      (PFN_vkCreateInstance)g_next_gipa(NULL, "vkCreateInstance");
  if (!create) return VK_ERROR_INITIALIZATION_FAILED;
  VkResult result = create(pCreateInfo, pAllocator, pInstance);
  if (result == VK_SUCCESS) g_instance = *pInstance;
  return result;
}

static VkResult VKAPI_CALL layer_create_device(
    VkPhysicalDevice physicalDevice, const void *pCreateInfo,
    const VkAllocationCallbacks *pAllocator, VkDevice *pDevice) {
  if (!pCreateInfo || !pDevice) return VK_ERROR_INITIALIZATION_FAILED;
  const CreateInfoPrefix *prefix = (const CreateInfoPrefix *)pCreateInfo;
  VkLayerDeviceCreateInfo *link = find_device_link(prefix->pNext);
  if (!link) return VK_ERROR_INITIALIZATION_FAILED;

  PFN_vkGetInstanceProcAddr next_gipa = link->u.pLayerInfo->pfnNextGetInstanceProcAddr;
  PFN_vkGetDeviceProcAddr next_gdpa = link->u.pLayerInfo->pfnNextGetDeviceProcAddr;
  link->u.pLayerInfo = link->u.pLayerInfo->pNext;
  if (!next_gipa || !next_gdpa) return VK_ERROR_INITIALIZATION_FAILED;

  PFN_vkCreateDevice create =
      (PFN_vkCreateDevice)next_gipa(g_instance, "vkCreateDevice");
  if (!create) return VK_ERROR_INITIALIZATION_FAILED;
  VkResult result = create(physicalDevice, pCreateInfo, pAllocator, pDevice);
  if (result != VK_SUCCESS) return result;

  g_next_gipa = next_gipa;
  g_next_gdpa = next_gdpa;
  int slot = add_device(*pDevice);
  if (slot >= 0) {
    lock();
    g_devices[slot].present =
        (PFN_vkQueuePresentKHR)next_gdpa(*pDevice, "vkQueuePresentKHR");
    g_devices[slot].get_queue =
        (PFN_vkGetDeviceQueue)next_gdpa(*pDevice, "vkGetDeviceQueue");
    g_devices[slot].get_queue2 =
        (PFN_vkGetDeviceQueue2)next_gdpa(*pDevice, "vkGetDeviceQueue2");
    g_devices[slot].destroy =
        (PFN_vkDestroyDevice)next_gdpa(*pDevice, "vkDestroyDevice");
    g_devices[slot].get_device_proc = next_gdpa;
    unlock();
  }
  return result;
}

/* ------------------------------------------------------------------ */
/* Exported loader interface                                           */
/* ------------------------------------------------------------------ */

VKAPI_ATTR PFN_vkVoidFunction VKAPI_CALL
vkGetInstanceProcAddr(VkInstance instance, const char *name) {
  return layer_get_instance_proc_addr(instance, name);
}

VKAPI_ATTR PFN_vkVoidFunction VKAPI_CALL
vkGetDeviceProcAddr(VkDevice device, const char *name) {
  return layer_get_device_proc_addr(device, name);
}

VKAPI_ATTR VkResult VKAPI_CALL vkNegotiateLoaderLayerInterfaceVersion(
    VkNegotiateLayerInterface *version) {
  if (!version) return VK_ERROR_INITIALIZATION_FAILED;
  if (version->loaderLayerInterfaceVersion > 2)
    version->loaderLayerInterfaceVersion = 2;
  version->pfnGetInstanceProcAddr = layer_get_instance_proc_addr;
  version->pfnGetDeviceProcAddr = layer_get_device_proc_addr;
  version->pfnGetPhysicalDeviceProcAddr = NULL;
  return VK_SUCCESS;
}
