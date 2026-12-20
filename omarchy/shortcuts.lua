-- Extra keys for mumle. Copy this to ~/.config/mumle/shortcuts.lua; Omarchy loads it while mumle
-- is the dictation backend.

o.bind("ALT + SHIFT + SPACE", "Toggle Norwegian dictation", "omarchy-dictation-mumle toggle no")

-- With the mumle:ralt_dictation XKB option (see the README), Right Alt is XF86Dictate: press it to
-- start, press it again to stop and type. Omarchy's own push-to-talk keys go, or holding Right
-- Ctrl (then AltGr) alone would record.
-- pcall(hl.unbind, "ALT + Alt_R")
-- pcall(hl.unbind, "ISO_Level3_Shift")
-- o.bind("XF86Dictate", "Toggle dictation", "omarchy-dictation toggle", { ignore_mods = true })
