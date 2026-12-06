-- system-fps-show shortcuts
-- One entry: Super+Alt+P. Then a progressive key map; Escape exits.
local fps_cmd = "omarchy-shell seedcm.system-fps-show-global "

o.bind("SUPER + ALT + P", "FPS 快捷键", hl.dsp.submap("fps"))

hl.define_submap("fps", function()
  o.bind("S", "FPS 设置", fps_cmd .. "openSettings")
  o.bind("O", "FPS 概览", fps_cmd .. "openInfo")
  o.bind("M", "FPS 合并切换", fps_cmd .. "toggleMerge")
  o.bind("T", "FPS 上下顺序", fps_cmd .. "toggleOrder")
  o.bind("J", "FPS 焦点行开关", fps_cmd .. "toggleFocusRow")
  o.bind("K", "FPS 整机行开关", fps_cmd .. "toggleGlobalRow")

  local global_details = {
    {"1", "openGlobalCpu", "FPS 整机 CPU 详情"},
    {"2", "openGlobalGpu", "FPS 整机 GPU 详情"},
    {"3", "openGlobalDisk", "FPS 整机硬盘详情"},
    {"4", "openGlobalMem", "FPS 整机内存详情"},
    {"5", "openGlobalNet", "FPS 整机网络详情"},
    {"6", "openGlobalRes", "FPS 整机分辨率详情"},
  }
  for _, item in ipairs(global_details) do
    o.bind(item[1], item[3], fps_cmd .. item[2])
  end

  local focus_details = {
    {"1", "openFocusName", "FPS 焦点名称详情"},
    {"2", "openFocusPid", "FPS 焦点 PID 详情"},
    {"3", "openFocusCpu", "FPS 焦点 CPU 详情"},
    {"4", "openFocusGpu", "FPS 焦点 GPU 详情"},
    {"5", "openFocusNet", "FPS 焦点网络详情"},
    {"6", "openFocusFps", "FPS 焦点 FPS 详情"},
  }
  for _, item in ipairs(focus_details) do
    o.bind("SHIFT + " .. item[1], item[3], fps_cmd .. item[2])
  end

  local focus_toggles = {
    {"1", "toggleFocusName", "FPS 焦点名称开关"},
    {"2", "toggleFocusPid", "FPS 焦点 PID 开关"},
    {"3", "toggleFocusCpu", "FPS 焦点 CPU 开关"},
    {"4", "toggleFocusGpu", "FPS 焦点 GPU 开关"},
    {"5", "toggleFocusNet", "FPS 焦点网络开关"},
    {"6", "toggleFocusFps", "FPS 焦点 FPS 开关"},
  }
  for _, item in ipairs(focus_toggles) do
    o.bind("CTRL + " .. item[1], item[3], fps_cmd .. item[2])
  end

  local global_toggles = {
    {"1", "toggleGlobalCpu", "FPS 整机 CPU 开关"},
    {"2", "toggleGlobalGpu", "FPS 整机 GPU 开关"},
    {"3", "toggleGlobalDisk", "FPS 整机硬盘开关"},
    {"4", "toggleGlobalMem", "FPS 整机内存开关"},
    {"5", "toggleGlobalNet", "FPS 整机网络开关"},
    {"6", "toggleGlobalRes", "FPS 整机分辨率开关"},
  }
  for _, item in ipairs(global_toggles) do
    o.bind("CTRL + SHIFT + " .. item[1], item[3], fps_cmd .. item[2])
  end

  o.bind("ESCAPE", "退出 FPS 快捷键", hl.dsp.submap("reset"))
end)
