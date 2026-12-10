-- system-info shortcuts
-- P opens the shortcut panel; C closes any open FPS info view from anywhere.
o.bind("SUPER + ALT + P", "系统信息快捷键", "omarchy-shell seedcm.system-info-global openShortcutHelp")
o.bind("SUPER + ALT + C", "关闭 FPS 界面", "omarchy-shell seedcm.system-info-global closeAll")

hl.define_submap("fps-settings", function()
  o.bind("UP", "FPS 设置向上", "omarchy-shell seedcm.system-info-global settingsUp")
  o.bind("DOWN", "FPS 设置向下", "omarchy-shell seedcm.system-info-global settingsDown")
  o.bind("LEFT", "FPS 设置减小", "omarchy-shell seedcm.system-info-global settingsLeft")
  o.bind("RIGHT", "FPS 设置增大", "omarchy-shell seedcm.system-info-global settingsRight")
  o.bind("RETURN", "FPS 设置执行", "omarchy-shell seedcm.system-info-global settingsEnter")
end)

hl.define_submap("fps-panel", function()
  o.bind("UP", "FPS 面板向上", "omarchy-shell seedcm.system-info-global shortcutUp")
  o.bind("DOWN", "FPS 面板向下", "omarchy-shell seedcm.system-info-global shortcutDown")
  o.bind("LEFT", "FPS 面板向左", "omarchy-shell seedcm.system-info-global shortcutLeft")
  o.bind("RIGHT", "FPS 面板向右", "omarchy-shell seedcm.system-info-global shortcutRight")
  o.bind("RETURN", "FPS 面板执行", "omarchy-shell seedcm.system-info-global shortcutEnter")
  o.bind("ESCAPE", "FPS 面板关闭", "omarchy-shell seedcm.system-info-global shortcutClose")
end)
