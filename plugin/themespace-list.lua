-- ThemeSpace in WezTerm's command palette. If the ThemeSpace hub has WezTerm, a pick is for
-- every app in its group. If not, it's for WezTerm, and nothing else is needed. The hub installs
-- this file alone. `themespace-alone.lua` is what works without it.
local wezterm = require("wezterm")
local has_alone, alone = pcall(require, "themespace-alone")
local swatches = { "background", "surface", "muted", "accent", "syntaxString", "syntaxKeyword", "syntaxNumber" }

local function say(window, text)
  window:toast_notification("ThemeSpace", text, nil, 5000)
end

local function program()
  local data = os.getenv("XDG_DATA_HOME")
  local file = io.open((data and data ~= "" and data or wezterm.home_dir .. "/.local/share") .. "/themespace/program")
  local path = file and file:read("*l")
  if file then
    file:close()
  end
  -- Asking one that's gone would be an error.
  local there = path and path ~= "" and io.open(path)
  if there then
    there:close()
    return path
  end
end

--- What the hub says. Nothing if it went wrong, and why, and false if there's none or it
--- doesn't have WezTerm.
local function run(...)
  local path = program()
  if not path then
    return false
  end
  -- WezTerm doesn't say how a program ended, only whether well.
  local ok, out, err = wezterm.run_child_process({ "/bin/sh", "-c", '"$@"; code=$?; [ $code != 3 ] || echo "themespace: not in the hub" >&2; exit $code', "sh", path, "pick", "--app", "wezterm", ... })
  if ok then
    return out
  elseif err:find("themespace: not in the hub", 1, true) then
    return false
  end
  return nil, (err:gsub("%s+$", ""))
end

local function gone()
  return nil, "WezTerm isn't in the hub any more."
end

--- What the hub can do for the list.
local hub = {}
local function asked(...)
  local said, why = run(...)
  if said == false then
    return gone()
  end
  return said, why
end
local function themes_of(said, why)
  local themes = said and {}
  for _, theme in ipairs(said and wezterm.json_parse(said).themes or {}) do
    -- Its ID is part of a command when it's picked.
    if theme.id:find("^%w[%w-]*$") then
      themes[#themes + 1] = theme
    end
  end
  return themes, why
end
-- The dashes are there as words someone typed can start with one too.
function hub.online(words)
  return themes_of(asked("--online", "--json", "--", words))
end
function hub.import(words)
  return themes_of(asked("--import", "--json", "--", words))
end
function hub.star(theme)
  local _, why = asked("--star", "--", theme.id)
  return why
end

local function count_of(n)
  return n .. (n == 1 and " theme" or " themes")
end

--- The list in `window`: first its tabs, and then the themes in one. `mode` is what a pick is
--- for. WezTerm's own selector takes no keys but its own, so what they'd do has rows.
local function open(window, pane, mode)
  local text, why = run("--json")
  if text == false and not has_alone then
    _, why = gone()
  end
  if why then
    return say(window, why)
  end
  local all = text and wezterm.json_parse(text) or alone.list()
  local act = text and hub or alone
  local pick = has_alone and alone.kept() or nil
  local worn = pick and pick.own and { ["own:" .. pick.own] = true } or { [all.light or ""] = true, [all.dark or ""] = true }
  local themes = has_alone and mode == "both" and alone.installed(all.themes) or all.themes
  local starred, by_id, has_official = {}, {}, false
  for _, id in ipairs(all.favorites or {}) do
    starred[id] = true
  end
  for _, theme in ipairs(themes) do
    by_id[theme.id] = theme
    has_official = has_official or theme.official == true
  end

  --- Shows rows, each with a label and what it does. `back` is for leaving it.
  local function choose(title, rows, back)
    local choices = {}
    for i, row in ipairs(rows) do
      choices[i] = { id = tostring(i), label = row[1] }
    end
    window:perform_action(
      wezterm.action.InputSelector({
        title = "ThemeSpace",
        choices = choices,
        fuzzy = true,
        description = title,
        fuzzy_description = title .. " · Find: ",
        action = wezterm.action_callback(function(_, _, id)
          local run_it = id and rows[tonumber(id)][2] or not id and back
          if run_it then
            run_it()
          end
        end),
      }),
      pane
    )
  end

  local function put_on(theme)
    local said, failed = false, nil
    if theme and not theme.id:find("^own:") then
      said, failed = run(theme.id, "--mode", mode)
    end
    if said and has_alone then
      alone.keep(nil)
    elseif said == false and has_alone then
      failed = alone.wear(theme and theme.id or "own", mode, theme and theme.online and theme or nil)
    elseif said == false then
      _, failed = gone()
    end
    if failed then
      return say(window, failed)
    end
    -- It has the files the hub writes in view, but not always one that's new.
    wezterm.reload_configuration()
  end

  local function half(theme)
    return mode == "both" and (theme.dark or theme.light) or theme[mode]
  end

  local function row_of(theme)
    local label, colors = {}, half(theme)
    for _, name in ipairs(swatches) do
      -- Both, as the chosen row swaps them.
      label[#label + 1] = { Foreground = { Color = colors[name] } }
      label[#label + 1] = { Background = { Color = colors[name] } }
      label[#label + 1] = { Text = "██" }
    end
    label[#label + 1] = "ResetAttributes"
    local name = theme.name:gsub("%c", " ")
    label[#label + 1] = { Text = (worn[theme.id] and " ● " or "   ") .. (starred[theme.id] and "★ " or "  ") .. name .. (theme.note and "  (" .. theme.note .. ")" or "") }
    return { wezterm.format(label), function()
      put_on(theme)
    end }
  end

  --- The themes of a tab or a collection, those worn first, then the favorites and their own.
  local function those(fits)
    local groups = { {}, {}, {}, {} }
    for _, theme in ipairs(themes) do
      if half(theme) and fits(theme) then
        local group = worn[theme.id] and 1 or starred[theme.id] and 2 or (theme.mine or theme.note == "installed") and 3 or 4
        table.insert(groups[group], theme)
      end
    end
    local found = {}
    for _, group in ipairs(groups) do
      for _, theme in ipairs(group) do
        found[#found + 1] = theme
      end
    end
    return found
  end

  local first
  local function back_to(run_it)
    return { "← Back", run_it }
  end

  local own_settings = { "                   My own settings", function()
    put_on(nil)
  end }

  local function show(title, found, back)
    local rows = { back and back_to(back) }
    for _, theme in ipairs(found) do
      rows[#rows + 1] = row_of(theme)
    end
    if title == "All" and pick then
      rows[#rows + 1] = own_settings
    end
    choose(("%s · %d of %d"):format(title, #found, #those(function()
      return true
    end)), rows, back)
  end

  --- Says what it waits for, and then does `done` with what came, unless someone left.
  local function wait(title, run_it, done)
    local left = false
    local function leave()
      left = true
      first()
    end
    choose(title, { back_to(leave) }, leave)
    local got, failed = run_it()
    if not left then
      done(got, failed)
    end
  end

  local function ask(title, done)
    window:perform_action(
      wezterm.action.PromptInputLine({
        description = title,
        action = wezterm.action_callback(function(_, _, line)
          if line then
            done(line)
          else
            first()
          end
        end),
      }),
      pane
    )
  end

  local function community(words)
    wait("Looking on ThemeSpace…", function()
      return act.online(words)
    end, function(got, failed)
      local rows = { back_to(first) }
      if not got then
        rows[2] = { "Try again", function()
          community(words)
        end }
        return choose(failed, rows, first)
      end
      rows[2] = { "Search ThemeSpace", function()
        ask("Search ThemeSpace for a theme's or an author's name", community)
      end }
      if words ~= "" then
        rows[3] = { "The newest", function()
          community("")
        end }
      end
      local found = 0
      for _, theme in ipairs(got) do
        -- One that's in the list already is that one, and Official has ThemeSpace's own.
        theme = by_id[theme.id] or theme
        if not theme.official and half(theme) then
          found = found + 1
          rows[#rows + 1] = row_of(theme)
        end
      end
      choose((words ~= "" and "Community: " .. words or "Community") .. " · " .. count_of(found), rows, first)
    end)
  end

  local function import()
    ask("Import a theme by its code or link, or several", function(line)
      if not line:find("%S") then
        return first()
      end
      wait("Importing…", function()
        return act.import(line)
      end, function(got, failed)
        if not got or not got[1] then
          return choose(failed or "There's nothing to import.", { back_to(first), { "Try again", import } }, first)
        end
        for i = #got, 1, -1 do
          local theme = by_id[got[i].id]
          if not theme then
            theme, by_id[got[i].id] = got[i], got[i]
            table.insert(themes, 1, theme)
          end
          theme.mine = not theme.official or nil
        end
        -- What comes with ThemeSpace isn't in Mine.
        local is_official = by_id[got[#got].id].official
        show(is_official and "Official" or "Mine", those(function(theme)
          return is_official and theme.official or not is_official and (theme.mine or theme.note == "installed")
        end), first)
      end)
    end)
  end

  local function collections()
    local rows = { back_to(first) }
    for _, one in ipairs(all.collections) do
      local members = {}
      for _, id in ipairs(one.themes) do
        members[id] = true
      end
      local found = those(function(theme)
        return members[theme.id]
      end)
      rows[#rows + 1] = { one.name .. "  (" .. count_of(#found) .. ")", function()
        show(one.name, found, collections)
      end }
    end
    choose("Collections", rows, first)
  end

  function first()
    local rows = {}
    local function tab(name, fits)
      local found = those(fits)
      rows[#rows + 1] = { ("%-14s%d"):format(name, #found), function()
        show(name, found, first)
      end }
    end
    tab("All", function()
      return true
    end)
    -- An older hub doesn't have them all.
    if all.favorites then
      tab("Favorites", function(theme)
        return starred[theme.id]
      end)
      tab("Mine", function(theme)
        return theme.mine or theme.note == "installed"
      end)
    end
    if has_official then
      tab("Official", function(theme)
        return theme.official
      end)
    end
    if all.favorites then
      rows[#rows + 1] = { "Community", function()
        community("")
      end }
    end
    if all.collections and all.collections[1] then
      rows[#rows + 1] = { ("%-14s%d"):format("Collections", #all.collections), collections }
    end
    if #rows == 1 then
      return show("All", those(function()
        return true
      end), nil)
    end
    if all.favorites then
      rows[#rows + 1] = { "Import", import }
    end
    for _, theme in ipairs(all.favorites and those(function(theme)
      return worn[theme.id] and not theme.id:find("^own:")
    end) or {}) do
      local name = theme.name:gsub("%c", " ")
      rows[#rows + 1] = { (starred[theme.id] and "★ Take %s out of Favorites" or "☆ Make %s a favorite"):format(name), function()
        local failed = act.star(theme, not starred[theme.id])
        if failed then
          return say(window, failed)
        end
        starred[theme.id] = not starred[theme.id] or nil
        first()
      end }
      if theme.mine and act.own then
        rows[#rows + 1] = { ("Take %s out of Mine"):format(name), function()
          local failed = act.own(theme, false)
          if failed then
            return say(window, failed)
          end
          theme.mine = nil
          first()
        end }
      end
    end
    -- All of them are here too, so typing a name finds one right away.
    for _, theme in ipairs(those(function()
      return true
    end)) do
      rows[#rows + 1] = row_of(theme)
    end
    if pick then
      rows[#rows + 1] = own_settings
    end
    local others = #all.others > 0 and " · also changes " .. table.concat(all.others, ", ") or ""
    if #others > 40 then
      others = (" · also changes %d other apps"):format(#all.others)
    end
    choose("ThemeSpace" .. others .. " · Esc closes", rows)
  end
  first()
end

local function list(mode)
  return wezterm.action_callback(function(window, pane)
    open(window, pane, mode)
  end)
end

if wezterm.gui then
  wezterm.on("augment-command-palette", function()
    return {
      { brief = "ThemeSpace: Themes", icon = "md_palette", action = list("both") },
      { brief = "ThemeSpace: Only for light mode", icon = "md_palette", action = list("light") },
      { brief = "ThemeSpace: Only for dark mode", icon = "md_palette", action = list("dark") },
    }
  end)
end
