-- system-info shortcuts
-- P opens the unified panel; C force-closes any open view.
-- Super+Alt+1/2/3 enter Focus/Global/View layers without the panel.
-- Inside a layer press its key; Esc leaves the layer.

local si = "omarchy-shell seedcm.system-info-global "
local function run(cmd)
  hl.exec_cmd(si .. cmd)
  hl.dispatch(hl.dsp.submap("reset"))
end

o.bind("SUPER + ALT + P", "系统信息面板", si .. "openShortcutHelp")
o.bind("SUPER + ALT + C", "强制关闭系统信息界面", si .. "closeAll")
o.bind("SUPER + ALT + 1", "焦点信息快捷键", hl.dsp.submap("si-focus"))
o.bind("SUPER + ALT + 2", "全局信息快捷键", hl.dsp.submap("si-global"))
o.bind("SUPER + ALT + 3", "信息查看快捷键", hl.dsp.submap("si-view"))

local focus_keys = {
  {"1", "focus1", "焦点信息 · 显示焦点信息"}, {"2", "focus2", "焦点信息 · 名称"},
  {"3", "focus3", "焦点信息 · PID"}, {"4", "focus4", "焦点信息 · CPU"},
  {"5", "focus5", "焦点信息 · GPU"}, {"6", "focus6", "焦点信息 · 网络"},
  {"7", "focus7", "焦点信息 · FPS"}, {"G", "focusGap", "焦点信息 · 间距"},
  {"F", "focusFont", "焦点信息 · 字体"}, {"R", "focusRefresh", "焦点信息 · 刷新"},
  {"D", "focusDock", "焦点信息 · 停靠"},
}
local global_keys = {
  {"1", "global1", "全局信息 · 合并"}, {"2", "global2", "全局信息 · 顺序"},
  {"3", "global3", "全局信息 · 显示全局信息"}, {"4", "global4", "全局信息 · CPU"},
  {"5", "global5", "全局信息 · GPU"}, {"6", "global6", "全局信息 · 硬盘"},
  {"7", "global7", "全局信息 · 内存"}, {"8", "global8", "全局信息 · 网络"},
  {"9", "global9", "全局信息 · 分辨率"}, {"G", "globalGap", "全局信息 · 间距"},
  {"F", "globalFont", "全局信息 · 字体"}, {"R", "globalRefresh", "全局信息 · 刷新"},
  {"D", "globalDock", "全局信息 · 停靠"},
}
local view_keys = {
  {"1", "view1", "查看 · 系统概览"}, {"2", "view2", "查看 · 全局 CPU"},
  {"3", "view3", "查看 · 全局 GPU"}, {"4", "view4", "查看 · 全局硬盘"},
  {"5", "view5", "查看 · 全局内存"}, {"6", "view6", "查看 · 全局网络"},
  {"7", "view7", "查看 · 全局分辨率"}, {"A", "viewA", "查看 · 焦点名称"},
  {"B", "viewB", "查看 · 焦点 PID"}, {"C", "viewC", "查看 · 焦点 CPU"},
  {"D", "viewD", "查看 · 焦点 GPU"}, {"E", "viewE", "查看 · 焦点网络"},
  {"F", "viewF", "查看 · 焦点 FPS"},
}

local function layer(name, items)
  hl.define_submap(name, function()
    for _, item in ipairs(items) do
      local key, fn, desc = item[1], item[2], item[3]
      o.bind(key, desc, function() run(fn) end)
    end
    o.bind("ESCAPE", "退出系统信息快捷键", hl.dsp.submap("reset"))
  end)
end
layer("si-focus", focus_keys)
layer("si-global", global_keys)
layer("si-view", view_keys)

hl.define_submap("fps-panel", function()
  o.bind("UP", "面板向上", si .. "shortcutUp")
  o.bind("DOWN", "面板向下", si .. "shortcutDown")
  o.bind("LEFT", "面板减少/左移", si .. "shortcutLeft")
  o.bind("RIGHT", "面板增加/右移", si .. "shortcutRight")
  o.bind("TAB", "下一栏", si .. "shortcutColumnNext")
  o.bind("SHIFT + TAB", "上一栏", si .. "shortcutColumnPrev")
  o.bind("RETURN", "面板执行", si .. "shortcutEnter")
  o.bind("ESCAPE", "关闭面板", si .. "shortcutClose")
end)
