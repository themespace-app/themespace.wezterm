-- What the plugin does without the ThemeSpace hub: the themes it carries, and wearing one or
-- two of them, or a color scheme WezTerm has.
local wezterm = require("wezterm")

local M = {}

local folder = assert(package.searchpath("themespace-alone", package.path)):match("^(.*)[/\\]plugin[/\\]") .. "/data/"
local state = os.getenv("XDG_STATE_HOME")
state = (state and state ~= "" and state or wezterm.home_dir .. "/.local/state") .. "/themespace/wezterm"
-- What was picked: `own`, a scheme WezTerm has, or `light` and `dark`, two of ours, which are
-- beside it as WezTerm's own kind of file.
local kept_at = state .. "/pick.json"
local names, themes

local function read(path)
  local file = io.open(path)
  local text = file and file:read("*a")
  if file then
    file:close()
  end
  return text
end

local function write(path, text)
  local file, why = io.open(path, "w")
  if not file then
    return why
  end
  file:write(text)
  file:close()
end

local function carried()
  if names then
    return
  end
  themes = {}
  for line in read(folder .. "themes.tsv"):gmatch("[^\n]+") do
    if not names then
      names = {}
      for name in line:match("^[^\t]*"):gmatch("%S+") do
        names[#names + 1] = name
      end
    else
      local id, name, light, dark = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)")
      themes[#themes + 1] = { id = id, name = name, light = light ~= "" and light or nil, dark = dark ~= "" and dark or nil }
    end
  end
end

local function colors(text, most)
  local found = {}
  for i = 1, text and most or 0 do
    found[names[i]] = "#" .. text:sub(i * 6 - 5, i * 6)
  end
  return text and found
end

function M.kept()
  local text = read(kept_at)
  -- An empty one is there so that WezTerm watches it.
  return text and text ~= "" and wezterm.json_parse(text) or nil
end

function M.keep(pick)
  return write(kept_at, pick and wezterm.json_encode(pick) or "")
end

--- Every theme. The first nine colors are those the list shows.
function M.list()
  carried()
  local pick = M.kept() or {}
  local all = {}
  for i, theme in ipairs(themes) do
    all[i] = { id = theme.id, name = theme.name, light = colors(theme.light, 9), dark = colors(theme.dark, 9) }
  end
  return { others = {}, light = pick.light, dark = pick.dark, themes = all }
end

--- With the schemes WezTerm has: those someone added first, and the ones it came with last.
function M.installed(ours)
  local built_in = wezterm.color.get_builtin_schemes()
  local function rows(schemes, note)
    local found = {}
    for name, c in pairs(schemes) do
      local ansi = c.ansi or {}
      local front = c.foreground or "#cccccc"
      found[#found + 1] = {
        id = "own:" .. name,
        name = name,
        note = note,
        dark = {
          background = c.background or "#000000", surface = ansi[1] or "#000000", muted = (c.brights or {})[1] or front, accent = ansi[5] or front,
          syntaxString = ansi[3] or front, syntaxKeyword = ansi[6] or front, syntaxNumber = ansi[4] or front,
        },
      }
    end
    table.sort(found, function(a, b)
      return a.name:lower() < b.name:lower()
    end)
    return found
  end
  local all = {}
  for _, some in ipairs({ rows(M.theirs or {}, "installed"), ours, rows(built_in, "built in") }) do
    for _, theme in ipairs(some) do
      all[#all + 1] = theme
    end
  end
  return all
end

--- Puts one on, and says what went wrong.
function M.wear(id, mode)
  wezterm.run_child_process({ "mkdir", "-p", state })
  if id == "own" then
    return M.keep(nil)
  elseif id:find("^own:") then
    return M.keep({ own = id:sub(5) })
  end
  carried()
  local by_id = {}
  for _, theme in ipairs(themes) do
    by_id[theme.id] = theme
  end
  local theme, old = by_id[id], M.kept() or {}
  if mode == "both" then
    mode = not theme.light and "dark" or not theme.dark and "light" or mode
  end
  local pick = { light = mode ~= "dark" and id or old.light or id, dark = mode ~= "light" and id or old.dark or id }
  for _, half in ipairs({ "light", "dark" }) do
    local one = by_id[pick[half]]
    local places = colors(one[half] or one.light or one.dark, #names)
    for name, color in pairs(places) do
      places[name] = color:sub(2)
    end
    places.name, places.mode = one.name, half
    local why = write(state .. "/" .. half .. ".toml", (read(folder .. "theme.toml"):gsub("{{([%w_]+)}}", places)))
    if why then
      return why
    end
  end
  return M.keep(pick)
end

--- Schemes someone wrote, in their settings or in a folder for them.
local function added(config)
  local found = {}
  local folders = { wezterm.config_dir .. "/colors" }
  for _, one in ipairs(config.color_scheme_dirs or {}) do
    folders[#folders + 1] = one
  end
  for _, one in ipairs(folders) do
    for _, file in ipairs(wezterm.glob(one .. "/*.toml")) do
      local ok, c, about = pcall(wezterm.color.load_scheme, file)
      if ok then
        found[about and about.name or file:match("([^/\\]+)%.toml$")] = c
      end
    end
  end
  for name, c in pairs(config.color_schemes or {}) do
    found[name] = c
  end
  return found
end

function M.apply(config)
  M.theirs = added(config)
  if read(kept_at) then
    wezterm.add_to_config_reload_watch_list(kept_at)
  end
  local pick = M.kept()
  if not pick then
    return
  elseif pick.own then
    config.colors = nil
    config.color_scheme = pick.own
    return
  end
  local is_light = wezterm.gui and wezterm.gui.get_appearance():find("Light")
  local ok, c = pcall(wezterm.color.load_scheme, state .. (is_light and "/light.toml" or "/dark.toml"))
  if ok then
    config.colors = c
  end
end

return M
