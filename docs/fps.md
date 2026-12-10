# FPS 是怎么拿到的

## 为什么不能直接读

Wayland 合成器只知道“表面提交了”，不知道某个客户端内部一帧画了多久；帧回调只发给客户端自己。Linux 也没有类似 Windows `PresentMon` 的通用每窗口呈现计数接口。

所以这个项目提供两种探针，都只在**你显式用 `system-info-launch` 启动程序**时装载：

- OpenGL：`LD_PRELOAD` 的 `libsysteminfoprobe_gl.so`；
- Vulkan：`VK_LAYER_PATH` + `VK_INSTANCE_LAYERS` 指定的 Vulkan 层 `libsysteminfoprobe_vk.so`。

没装载探针时，程序不会伪造 FPS；栏上显示 `--`，弹窗给出启动参数。

## OpenGL

`system-info-launch` 把 `libsysteminfoprobe_gl.so` 加进 `LD_PRELOAD`。它拦截：

- `eglSwapBuffers`
- `eglSwapBuffersWithDamageEXT` / `KHR`
- `glXSwapBuffers`
- `eglGetProcAddress` / `glXGetProcAddressARB` 里对上述函数的查询

很多工具包不是直接链接 swap 函数，而是通过 `eglGetProcAddress` 拿指针，所以两个查询入口也要一起拦。计数发生在调用真正的驱动函数之前，记录的是“这一帧提交的时刻”。

## Vulkan

Vulkan 应用通过 loader 的 dispatch 表调用驱动，简单 `LD_PRELOAD` 拦不到设备级函数，因此使用 Vulkan 层：

```
VK_LAYER_PATH=$PROBE/vk64
VK_INSTANCE_LAYERS=VK_LAYER_SYSTEM_INFO_probe
```

层的入口：

1. `vkCreateInstance`：从 loader 的 `VK_LAYER_LINK_INFO` 链里取下一层的 `vkGetInstanceProcAddr`，并把自己的实例级函数挂进去。
2. `vkCreateDevice`：同样从设备链取下一层的 `vkGetInstanceProcAddr` / `vkGetDeviceProcAddr`，创建设备后缓存下一层的 `vkQueuePresentKHR`、`vkGetDeviceQueue`、`vkDestroyDevice`。
3. `vkGetDeviceQueue` / `vkGetDeviceQueue2`：记录 `VkQueue` 属于哪个设备。
4. `vkQueuePresentKHR`：记录一帧，再调用下一层的真实 present。
5. `vkGetInstanceProcAddr` / `vkGetDeviceProcAddr`：把上述包装函数交给 loader 和应用程序，其余函数原样转发。

manifest 里的 `name` 是 `VK_LAYER_SYSTEM_INFO_probe`，只通过环境变量启用，不写系统全局的 `/usr/share/vulkan/implicit_layer.d`，所以不会影响没有用 `system-info-launch` 启动的程序。

## 共享内存格式

每个进程、每种 API 一个文件：

```
/dev/shm/system-info/<pid>-<opengl|vulkan>.bin
```

C 结构（4168 字节，和 Python 的 `struct "<8sIIiIQQQ512QII16s"` 对应）：

```c
struct {
  char magic[8];        // "SYSINFOP"
  uint32_t version;     // 1
  uint32_t api;         // 1 GL, 2 VK
  int32_t pid;
  uint32_t ring_size;   // 512
  uint64_t start_ns;    // CLOCK_MONOTONIC
  uint64_t seq;         // seqlock，奇数表示正在写
  uint64_t total_frames;
  uint64_t timestamps[512];
  uint32_t index;
  uint32_t reserved;
  char api_name[16];
}
```

写者只做：

```
seq++（奇数）
ring[index % 512] = now
index++
seq++（偶数）
```

读者读完整文件，再读一次 `seq`；只有两次 `seq` 相同且为偶数才接受，否则下一周期重试。最多保留 512 个时间戳（165 Hz 约 3 秒）。

守护进程取焦点进程树里所有探针文件，选**最新一帧**的那个；用最近 1 秒内的间隔取中位数算 FPS，再指数平滑。这样 60 / 120 / 165 Hz 都能稳定显示，不会因为一两帧抖动跳来跳去。

## 32 位

`install.sh` 会尝试用 `gcc -m32` 编译 32 位版本，放在 `probe/32` 和 `probe/vk32`。`system-info-launch` 会检查参数里的 `.exe` 是 PE32 还是 PE32+，或者 ELF 是 32 位还是 64 位，选择对应目录；识别不到时可用 `SYSTEM_INFO_32=1` 强制。

## Steam / Proton

Steam 的启动项：

```
system-info-launch %command%
```

`system-info-launch` 设置的环境变量会被 Steam Linux Runtime / Proton 继承；探针和 manifest 都在 `$HOME` 下，容器里可见（Flatpak Steam 的沙箱路径可能不同，需要自行确认）。Vulkan 层在游戏进程里由 loader 加载，DXVK 的 present 也会经过 `vkQueuePresentKHR`。

## MangoHud 回退

如果已经装了 MangoHud，并且正在写日志（`~/.local/share/MangoHud/*.log`，默认按 `F2` 开关日志），守护进程会读最新日志最后一行的 `fps,frametime`。适合不想改启动项、只想看 MangoHud 数字的场景。注意有些 MangoHud 配置只在退出时才落盘，这时日志不会实时更新；探针仍是首选。

## 限制与注意

- **必须在启动时装载**。已经运行的游戏不能事后附加（本工具不做 ptrace 注入）。
- **反作弊**：第三方 Vulkan 层和 `LD_PRELOAD` 与部分反作弊不兼容，可能被拒绝或导致游戏退出。只建议在单机/离线游戏使用。
- **静态画面**：如果游戏暂停或画面不变，探针仍按呈现调用计数；多数引擎暂停后不再 present，此时会显示 0 或空闲。
- **多 API 混合**：一个进程同时有 GL 和 Vulkan 文件时，取最新一帧的来源，避免重复计数。
- **没有探针**：MangoHud 也没有日志时，FPS 保持 `--`，不会用 GPU 占用率反推。
