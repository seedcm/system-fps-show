/* The small slice of Vulkan needed by an implicit layer that only counts
 * vkQueuePresentKHR. Kept local so the probe builds without vulkan-headers. */
#ifndef FPSPROBE_VK_MIN_H
#define FPSPROBE_VK_MIN_H

#include <stdint.h>

#define VKAPI_ATTR __attribute__((visibility("default")))
#define VKAPI_CALL
#define VK_SUCCESS 0
#define VK_ERROR_INITIALIZATION_FAILED (-3)

#define VK_STRUCTURE_TYPE_LOADER_INSTANCE_CREATE_INFO 47
#define VK_STRUCTURE_TYPE_LOADER_DEVICE_CREATE_INFO 48
#define VK_LAYER_LINK_INFO 0

typedef int32_t VkResult;
typedef int32_t VkStructureType;
typedef int32_t VkLayerFunction;

typedef struct VkInstance_T *VkInstance;
typedef struct VkPhysicalDevice_T *VkPhysicalDevice;
typedef struct VkDevice_T *VkDevice;
typedef struct VkQueue_T *VkQueue;
typedef struct VkAllocationCallbacks VkAllocationCallbacks;

typedef void (*PFN_vkVoidFunction)(void);
typedef PFN_vkVoidFunction (*PFN_vkGetInstanceProcAddr)(VkInstance instance,
                                                        const char *name);
typedef PFN_vkVoidFunction (*PFN_vkGetDeviceProcAddr)(VkDevice device,
                                                      const char *name);
typedef PFN_vkVoidFunction (*PFN_GetPhysicalDeviceProcAddr)(VkInstance instance,
                                                            const char *name);

typedef VkResult (*PFN_vkCreateInstance)(const void *pCreateInfo,
                                         const VkAllocationCallbacks *pAllocator,
                                         VkInstance *pInstance);
typedef VkResult (*PFN_vkCreateDevice)(VkPhysicalDevice physicalDevice,
                                       const void *pCreateInfo,
                                       const VkAllocationCallbacks *pAllocator,
                                       VkDevice *pDevice);
typedef VkResult (*PFN_vkQueuePresentKHR)(VkQueue queue,
                                          const void *pPresentInfo);
typedef void (*PFN_vkGetDeviceQueue)(VkDevice device, uint32_t queueFamilyIndex,
                                     uint32_t queueIndex, VkQueue *pQueue);
typedef void (*PFN_vkGetDeviceQueue2)(VkDevice device, const void *pQueueInfo,
                                      VkQueue *pQueue);
typedef void (*PFN_vkDestroyDevice)(VkDevice device,
                                    const VkAllocationCallbacks *pAllocator);

typedef struct VkLayerInstanceLink_ {
  struct VkLayerInstanceLink_ *pNext;
  PFN_vkGetInstanceProcAddr pfnNextGetInstanceProcAddr;
  PFN_GetPhysicalDeviceProcAddr pfnNextGetPhysicalDeviceProcAddr;
} VkLayerInstanceLink;

typedef struct {
  int32_t sType;
  const void *pNext;
  VkLayerFunction function;
  union {
    VkLayerInstanceLink *pLayerInfo;
    void *pfnSetInstanceLoaderData;
  } u;
} VkLayerInstanceCreateInfo;

typedef struct VkLayerDeviceLink_ {
  struct VkLayerDeviceLink_ *pNext;
  PFN_vkGetInstanceProcAddr pfnNextGetInstanceProcAddr;
  PFN_vkGetDeviceProcAddr pfnNextGetDeviceProcAddr;
} VkLayerDeviceLink;

typedef struct {
  int32_t sType;
  const void *pNext;
  VkLayerFunction function;
  union {
    VkLayerDeviceLink *pLayerInfo;
    void *pfnSetDeviceLoaderData;
  } u;
} VkLayerDeviceCreateInfo;

typedef struct {
  int32_t sType; /* LAYER_NEGOTIATE_INTERFACE_STRUCT == 1 */
  void *pNext;
  uint32_t loaderLayerInterfaceVersion;
  PFN_vkGetInstanceProcAddr pfnGetInstanceProcAddr;
  PFN_vkGetDeviceProcAddr pfnGetDeviceProcAddr;
  PFN_GetPhysicalDeviceProcAddr pfnGetPhysicalDeviceProcAddr;
} VkNegotiateLayerInterface;

#endif
