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
-- The favorites' IDs on the first line, and then the themes from online that were starred,
-- imported or put on: the row that came, the names of its colors, and `m` if it's in Mine.
-- WezTerm doesn't watch this one, as reading the settings again closes the list.
local library_at = state .. "/library.tsv"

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

--- The parts of a line between its tabs.
local function parts_of(line)
  local parts = {}
  for part in (line .. "\t"):gmatch("([^\t]*)\t") do
    parts[#parts + 1] = part
  end
  return parts
end

local function words_of(text)
  local words = {}
  for word in (text or ""):gmatch("%S+") do
    words[#words + 1] = word
  end
  return words
end

--- The themes that come with the plugin, with the names of their colors, and of the
--- collections.
local carried_names, carried_themes, collections
local function carried()
  if carried_names then
    return carried_names, carried_themes
  end
  carried_themes, collections = {}, {}
  for line in read(folder .. "themes.tsv"):gmatch("[^\n]+") do
    local parts = parts_of(line)
    if not carried_names then
      carried_names = words_of(parts[1])
      for name in (parts[2] or ""):gmatch("[^|]+") do
        collections[#collections + 1] = { name = name, themes = {} }
        collections[name] = collections[#collections].themes
      end
    else
      local id, name, light, dark = parts[1], parts[2], parts[3], parts[4]
      carried_themes[#carried_themes + 1] = { id = id, name = name, light = light ~= "" and light or nil, dark = dark ~= "" and dark or nil, names = carried_names, official = true }
      for name in (parts[6] or ""):gmatch("[^|]+") do
        table.insert(collections[name], id)
      end
    end
  end
  return carried_names, carried_themes
end

--- A name without control characters or broken letters, and of 60 letters at most.
local function clean(name)
  local letters = {}
  for letter in name:gmatch("[^\128-\191][\128-\191]*") do
    local first = letter:byte()
    if #letters < 60 and #letter == (first < 128 and 1 or first < 224 and 2 or first < 240 and 3 or 4) then
      letters[#letters + 1] = (letter:find("^%c") or letter:find("^\194[\128-\159]")) and " " or letter
    end
  end
  return table.concat(letters)
end

--- The theme on a line from online. Anyone can share one, so nothing unless it's plainly one.
local function theme_of(names, line)
  local parts = parts_of(line)
  local id, name = parts[1], parts[2]
  if not name or not id:find("^%w[%w-]*$") or #id > 64 then
    return nil
  end
  local has = {}
  for _, one in ipairs(names) do
    has[one] = true
  end
  for _, one in ipairs((carried())) do
    if not has[one] then
      return nil
    end
  end
  local halves = {}
  for i, mode in ipairs({ "light", "dark" }) do
    local half = parts[i + 2] or ""
    if half ~= "" and (#half ~= #names * 6 or half:find("%X")) then
      return nil
    end
    halves[mode] = half ~= "" and half or nil
  end
  if not halves.light and not halves.dark then
    return nil
  end
  return { id = id:lower(), name = clean(name), light = halves.light, dark = halves.dark, names = names, online = true }
end

local function named_colors(names, text)
  local found = {}
  for i, name in ipairs(names) do
    found[name] = "#" .. text:sub(i * 6 - 5, i * 6)
  end
  return found
end

--- The same theme with the colors the list shows.
local function shown(theme)
  local one = {}
  for key, value in pairs(theme) do
    one[key] = value
  end
  for _, mode in ipairs({ "light", "dark" }) do
    one[mode] = theme[mode] and named_colors(theme.names, theme[mode])
  end
  one.row = theme
  return one
end

function M.kept()
  local text = read(kept_at)
  -- An empty one is there so that WezTerm watches it.
  return text and text ~= "" and wezterm.json_parse(text) or nil
end

function M.keep(pick)
  return write(kept_at, pick and wezterm.json_encode(pick) or "")
end

--- What someone starred, and what they have from online.
local function library()
  local all = { favorites = {}, themes = {} }
  local first = true
  for line in (read(library_at) or ""):gmatch("([^\n]*)\n") do
    if first then
      first, all.favorites = false, words_of(line)
    else
      local parts = parts_of(line)
      local theme = theme_of(words_of(parts[5]), line)
      if theme then
        theme.mine = parts[6] == "m" or nil
        all.themes[#all.themes + 1] = theme
      end
    end
  end
  return all
end

--- Keeps it, but for themes that aren't starred, imported or on any more.
local function save(all, pick)
  local needed = {}
  for _, id in ipairs(all.favorites) do
    needed[id] = true
  end
  pick = pick or M.kept() or {}
  needed[pick.light or ""], needed[pick.dark or ""] = true, true
  local lines = { table.concat(all.favorites, " ") }
  for _, theme in ipairs(all.themes) do
    if theme.mine or needed[theme.id] then
      lines[#lines + 1] = table.concat({ theme.id, theme.name, theme.light or "", theme.dark or "", table.concat(theme.names, " "), theme.mine and "m" or "" }, "\t")
    end
  end
  wezterm.run_child_process({ "mkdir", "-p", state })
  return write(library_at, table.concat(lines, "\n") .. "\n")
end

--- Puts a theme from online first in `all`, or changes the one that's there.
local function hold(all, theme, mine)
  for i, one in ipairs(all.themes) do
    if one.id == theme.id then
      table.remove(all.themes, i)
      break
    end
  end
  if theme.online then
    theme.row.mine = mine
    table.insert(all.themes, 1, theme.row)
  end
end

--- Makes a theme a favorite, or not one any more. Like the two after it, it says what went wrong.
function M.star(theme, starred)
  local all = library()
  for i = #all.favorites, 1, -1 do
    if all.favorites[i] == theme.id then
      table.remove(all.favorites, i)
    end
  end
  if starred then
    table.insert(all.favorites, 1, theme.id)
  end
  hold(all, theme, theme.mine)
  return save(all)
end

--- Puts a theme from online in Mine, or takes it out.
function M.own(theme, mine)
  local all = library()
  hold(all, theme, mine or nil)
  return save(all)
end

--- Every theme, with those from online first.
function M.list()
  local _, ours = carried()
  local pick, mine = M.kept() or {}, library()
  local themes = {}
  for _, some in ipairs({ mine.themes, ours }) do
    for _, theme in ipairs(some) do
      themes[#themes + 1] = shown(theme)
    end
  end
  return { others = {}, light = pick.light, dark = pick.dark, favorites = mine.favorites, collections = collections, themes = themes }
end

--- What people published with these words, or the newest. Nothing if it couldn't be asked, and
--- why. It sends only the words.
function M.online(words)
  local server = os.getenv("THEMESPACE_SERVER")
  server = server and server ~= "" and server or "https://themespace.app"
  -- Asking a program that's not there would be an error, and a shell says so.
  local ok, out, err = wezterm.run_child_process({ "/bin/sh", "-c", 'command -v curl >/dev/null || { echo "no curl" >&2; exit 1; }; exec curl "$@"', "sh", "-fsSL", "--max-time", "15", "--max-filesize", "4000000", "--proto", "=https,http", "--get", "--data-urlencode", "q=" .. words, server .. "/api/plugins/wezterm/themes" })
  if not ok then
    return nil, err:find("^no curl") and "Searching online needs curl." or "Couldn't reach ThemeSpace."
  end
  local _, ours = carried()
  local known = {}
  for _, theme in ipairs(ours) do
    known[theme.id] = theme
  end
  local names, themes = nil, {}
  for line in out:gmatch("[^\r\n]+") do
    if not names then
      names = words_of(parts_of(line)[1])
    else
      local theme = theme_of(names, line)
      if theme then
        themes[#themes + 1] = shown(known[theme.id] or theme)
      end
    end
  end
  if not names then
    return nil, "Couldn't reach ThemeSpace."
  end
  return themes
end

--- The codes in what someone pasted: codes, or links that end in one.
local function codes(text)
  local found = {}
  for word in text:gmatch("[^%s,]+") do
    local code = word:gsub("[?#].*$", ""):gsub("/+$", ""):match("[^/]*$"):gsub("%-", ""):upper()
    if #code < 5 or #code > 8 or code:find("%W") then
      return {}
    end
    found[#found + 1] = code
  end
  return found
end

--- Gets the themes that codes or links name, and puts them in Mine. Nothing if one of them
--- can't be had, and why.
function M.import(text)
  local found = {}
  local asked = codes(text)
  if #asked == 0 then
    return nil, "That isn't a theme's code or link."
  end
  for _, code in ipairs(asked) do
    local themes, why = M.online(code)
    local theme = themes and themes[1]
    if not theme or not theme.official and theme.id:gsub("%-", ""):upper() ~= code then
      return nil, why or ("No theme you can open has the code %s."):format(code)
    end
    found[#found + 1] = theme
  end
  for _, theme in ipairs(found) do
    local why = theme.online and M.own(theme, true)
    if why then
      return nil, why
    end
  end
  return found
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
  local all = rows(M.theirs or {}, "installed")
  for _, some in ipairs({ ours, rows(built_in, "built in") }) do
    for _, theme in ipairs(some) do
      all[#all + 1] = theme
    end
  end
  return all
end

--- Puts one on by its ID, and says what went wrong. One that was just found online comes along.
function M.wear(id, mode, found)
  wezterm.run_child_process({ "mkdir", "-p", state })
  if id == "own" then
    return M.keep(nil)
  elseif id:find("^own:") then
    return M.keep({ own = id:sub(5) })
  end
  local all, old, by_id = library(), M.kept() or {}, {}
  if found then
    hold(all, found, found.mine)
  end
  for _, some in ipairs({ all.themes, (select(2, carried())) }) do
    for _, one in ipairs(some) do
      by_id[one.id] = one
    end
  end
  local theme = by_id[id]
  if mode == "both" then
    mode = not theme.light and "dark" or not theme.dark and "light" or mode
  end
  local function other(one)
    return by_id[one or ""] and one or id
  end
  local pick = { light = mode ~= "dark" and id or other(old.light), dark = mode ~= "light" and id or other(old.dark) }
  for _, half in ipairs({ "light", "dark" }) do
    local one = by_id[pick[half]]
    local places = {}
    for name, color in pairs(named_colors(one.names, one[half] or one.light or one.dark)) do
      places[name] = color:sub(2)
    end
    -- It's between quotes there.
    places.name, places.mode = one.name:gsub('[\\"]', "\\%0"), half
    local why = write(state .. "/" .. half .. ".toml", (read(folder .. "theme.toml"):gsub("{{([%w_]+)}}", places)))
    if why then
      return why
    end
  end
  -- The pick last, as WezTerm reads its settings again once that changes.
  return save(all, pick) or M.keep(pick)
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
