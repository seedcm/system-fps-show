-- system-fps-show shortcuts
-- P opens the shortcut panel; C closes any open FPS info view from anywhere.
o.bind("SUPER + ALT + P", "FPS 快捷键", "omarchy-shell seedcm.system-fps-show-global openShortcutHelp")
o.bind("SUPER + ALT + C", "关闭 FPS 界面", "omarchy-shell seedcm.system-fps-show-global closeAll")

hl.define_submap("fps-settings", function()
  o.bind("UP", "FPS 设置向上", "omarchy-shell seedcm.system-fps-show-global settingsUp")
  o.bind("DOWN", "FPS 设置向下", "omarchy-shell seedcm.system-fps-show-global settingsDown")
  o.bind("LEFT", "FPS 设置减小", "omarchy-shell seedcm.system-fps-show-global settingsLeft")
  o.bind("RIGHT", "FPS 设置增大", "omarchy-shell seedcm.system-fps-show-global settingsRight")
end)
