--------------------------------------------------------------------------------
-- AUTOSTART & SYSTEM INITIALIZATION
-- Managed by Quickshell Settings - regenerated when you press Apply.
--------------------------------------------------------------------------------

hl.on("hyprland.start", function ()
    hl.exec_cmd("~/.config/quickshell/shared/qs-run.sh -c topbar -d")
    hl.exec_cmd("~/.config/quickshell/welcome/autostart.sh")
    hl.exec_cmd("~/.config/quickshell/lockscreen/lock.sh")
    hl.exec_cmd("command -v hyprsunset >/dev/null 2>&1 && hyprsunset")
    hl.exec_cmd("~/.config/quickshell/settings/apply-gtk-accent.sh '#7cc7f5' 'dark'")
    -- The password prompt for actions that need root. It is not on PATH, so start its service.
    hl.exec_cmd("systemctl --user start hyprpolkitagent")
end)
