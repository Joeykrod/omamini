-- Keep only your personal keybinding overrides here. Add new bindings with
-- o.bind or replace defaults with o.rebind.

-- See current bindings and descriptions:
--   omamini menu keybindings --print

-- Omamini: terminal agent (guided setup/repair + AI code agent).
-- NOTE: the Omamini launcher on SUPER + SPACE is intentionally left untouched.
o.bind("SUPER + ALT + A", "Omamini agent", "omamini-agent")

-- To disable every Omamini default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omamini"):
--   omamini_default_bindings = false
