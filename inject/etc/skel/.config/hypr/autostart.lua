-- Omarchy Lite: re-apply the config once at startup.
-- On old GLES GPUs Hyprland can compile its color-management shader from
-- built-in defaults before user overrides load. This first exec-once makes
-- the injected render settings take effect immediately.
o.exec_on_start("hyprctl reload")

-- Extra autostart processes.
-- o.launch_on_start("my-service")
