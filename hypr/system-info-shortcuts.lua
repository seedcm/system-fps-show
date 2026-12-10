-- system-info shortcuts
-- P opens the unified panel; C force-closes any open view.
-- The panel uses arrows only; Enter enters a setting or confirms it.

local si = "omarchy-shell seedcm.system-info-global "

o.bind("SUPER + ALT + P", "系统信息面板", si .. "openShortcutHelp")
o.bind("SUPER + ALT + C", "强制关闭系统信息界面", si .. "closeAll")

hl.define_submap("system-info-panel", function()
  o.bind("UP", "面板向上", si .. "shortcutUp", { repeating = true })
  o.bind("DOWN", "面板向下", si .. "shortcutDown", { repeating = true })
  o.bind("LEFT", "选择左栏/减小", si .. "shortcutLeft", { repeating = true })
  o.bind("RIGHT", "选择右栏/增大", si .. "shortcutRight", { repeating = true })
  o.bind("RETURN", "进入设置/确认", si .. "shortcutEnter")
  o.bind("ESCAPE", "取消编辑或关闭面板", si .. "shortcutEscape")
end)
