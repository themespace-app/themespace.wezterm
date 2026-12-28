-- ThemeSpace in WezTerm: `apply_to_config` puts on what was picked, and adds the themes to
-- the command palette.
local wezterm = require("wezterm")

for _, plugin in ipairs(wezterm.plugin.list()) do
  if plugin.url:find("themespace.wezterm", 1, true) then
    local folder = plugin.plugin_dir .. "/plugin/?.lua"
    if not package.path:find(folder, 1, true) then
      package.path = package.path .. ";" .. folder
    end
  end
end

local M = {}

function M.apply_to_config(config)
  require("themespace-list")
  require("themespace-alone").apply(config)
end

return M
