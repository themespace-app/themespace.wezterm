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

--- What the hub says. Nothing if it went wrong, and false if there's none or it doesn't
--- have WezTerm.
local function run(window, ...)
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
  say(window, err)
end

local function list(mode)
  return wezterm.action_callback(function(window, pane)
    local text = run(window, "--json")
    if text == nil then
      return
    elseif not text and not has_alone then
      return say(window, "WezTerm isn't in the hub any more.")
    end
    local all = text and wezterm.json_parse(text) or alone.list()
    local pick = has_alone and alone.kept() or nil
    local themes = has_alone and mode == "both" and alone.installed(all.themes) or all.themes
    local worn = pick and pick.own and { ["own:" .. pick.own] = true } or { [all.light or ""] = true, [all.dark or ""] = true }
    local choices = {}
    for _, theme in ipairs(themes) do
      local colors = mode == "both" and (theme.dark or theme.light) or theme[mode]
      if colors then
        local on = worn[theme.id]
        local label = {}
        for _, name in ipairs(swatches) do
          -- Both, as the chosen row swaps them.
          label[#label + 1] = { Foreground = { Color = colors[name] } }
          label[#label + 1] = { Background = { Color = colors[name] } }
          label[#label + 1] = { Text = "██" }
        end
        label[#label + 1] = "ResetAttributes"
        label[#label + 1] = { Text = (on and "  ● " or "    ") .. theme.name .. (theme.note and "  (" .. theme.note .. ")" or "") }
        table.insert(choices, on and 1 or #choices + 1, { id = theme.id, label = wezterm.format(label) })
      end
    end
    if pick then
      choices[#choices + 1] = { id = "own", label = "                  My own settings" }
    end
    local others = #all.others > 0 and " Also changes " .. table.concat(all.others, ", ") .. "." or ""
    window:perform_action(
      wezterm.action.InputSelector({
        title = "ThemeSpace",
        choices = choices,
        fuzzy = true,
        description = "Pick a theme." .. others .. " Enter puts it on, Esc leaves.",
        fuzzy_description = "Pick a theme." .. others .. " Find: ",
        action = wezterm.action_callback(function(window, _, id)
          if not id then
            return
          end
          local said = false
          if id ~= "own" and not id:find("^own:") then
            said = run(window, id, "--mode", mode)
          end
          if said and has_alone then
            alone.keep(nil)
          elseif said == false and has_alone then
            local why = alone.wear(id, mode)
            if why then
              return say(window, why)
            end
          end
          -- It has the files the hub writes in view, but not always one that's new.
          if said ~= nil then
            wezterm.reload_configuration()
          end
        end),
      }),
      pane
    )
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
