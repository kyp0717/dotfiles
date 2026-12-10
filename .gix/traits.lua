-- .gix/traits.lua — Context traits for kyp0717/dotfiles
-- Compiled by `gix build` / `gix update` into .agents/traits/<kind>-<seq>-<slug>.json
-- and indexed from root AGENTS.md.
--
-- Store project traits in Supabase (`gix trait add --project kyp0717/dotfiles ...`) and
-- reference them here with gix.trait("slug") or gix.bundle("slug").
local gix = require("gix")

-- No project traits wired yet. Example:
-- return gix.combine(gix.trait("commands"), gix.trait("architecture-and-layout"))
return gix.combine()
