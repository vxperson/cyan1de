--------------------------------------------------------------------------------
-- AUTOSTART & SYSTEM INITIALIZATION
-- Managed by Quickshell Settings - regenerated when you press Apply.
--------------------------------------------------------------------------------

hl.on("hyprland.start", function ()
    hl.exec_cmd("~/.config/quickshell/shared/qs-run.sh -c topbar -d")
    hl.exec_cmd("~/.config/quickshell/welcome/autostart.sh")
    hl.exec_cmd("~/.config/quickshell/lockscreen/lock.sh")
    hl.exec_cmd("command -v hyprsunset >/dev/null 2>&1 && hyprsunset")
    hl.exec_cmd("/home/fish/.config/quickshell/settings/apply-gtk-accent.sh '#7d67ba' 'dark'")
    hl.exec_cmd("command -v hyprpolkitagent >/dev/null 2>&1 && hyprpolkitagent")
    hl.exec_cmd("discord")
end)
