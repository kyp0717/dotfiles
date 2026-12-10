-- .gix/init.lua — Declarative GixLua manifest
-- Built-in gix system traits and skills are injected automatically on gix build.
-- Compiled artifacts live under .agents/ (traits/*.json, skills/*/SKILL.md, plans/*.json, mcp_config.json).
-- Refresh workspace:       gix update
-- Verify zero drift in CI: gix build --check

local gix = require("gix")
local config = gix.config_builder()

config.project = "kyp0717/dotfiles"

config.use = require("bundles")

config.context = require("traits")

config.skills = require("skills")

config.mcp = require("mcps")

config.plans = require("plans")

return config
