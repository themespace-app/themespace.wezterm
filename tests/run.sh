#!/bin/sh
# Tries the plugin in the real WezTerm, in a home of its own: tests/run.sh [wezterm]
# It needs a display, which can be one that nobody sees: xvfb-run -a tests/run.sh
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
home=$(mktemp -d)
export HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" XDG_STATE_HOME="$home/.local/state" XDG_CACHE_HOME="$home/.cache"
mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME/themespace"
hub="$home/hub"
step() { echo "- $1"; }
fail() { grep -v "window manager name" "$home/log" >&2 || true; cat "$home/asked" "$home/said" "$XDG_STATE_HOME/themespace/wezterm/pick.json" >&2 || true; echo "FAILED: $1" >&2; exit 1; }
same() { [ "$1" = "$2" ] || fail "\"$1\" is not \"$2\""; }
# Up to 5 seconds, for what an app does in its own time.
until_so() {
  what=$1; shift
  for _ in $(seq 50); do if "$@"; then return; fi; sleep 0.1; done
  fail "$what"
}
app=$(command -v "${1:-wezterm}")
config="$XDG_CONFIG_HOME/wezterm"
mkdir -p "$config/colors"
printf '[metadata]\nname = "Mine"\n[colors]\nforeground = "#abcdef"\nbackground = "#654321"\nansi = ["#000000","#111111","#222222","#333333","#444444","#555555","#666666","#777777"]\nbrights = ["#000000","#111111","#222222","#333333","#444444","#555555","#666666","#777777"]\n' >"$config/colors/mine.toml"
# As it's installed: from a repository.
cp -r "$here" "$home/themespace.wezterm"; rm -rf "$home/themespace.wezterm/.git"
git init -q -b main "$home/themespace.wezterm"
git -C "$home/themespace.wezterm" add -A
git -C "$home/themespace.wezterm" -c user.name=me -c user.email=me@example.com commit -qm plugin
cat >"$config/wezterm.lua" <<END
local wezterm = require("wezterm")
local config = wezterm.config_builder()
config.colors = { background = "#123456" }
config.check_for_updates = false
-- Its other ways to draw crash without a graphics card.
config.front_end = "WebGpu"
wezterm.plugin.require("file://$home/themespace.wezterm").apply_to_config(config)
-- What the test asks for, and what it's told, a few times a second. A window that has nothing
-- to draw doesn't say so itself, and each time the settings are read this starts again.
local function look()
  wezterm.time.call_after(0.3, look)
  local window = wezterm.gui.gui_windows()[1]
  if not window then
    return
  end
  if os.rename("$home/ask", "$home/ask.taken") then
    local file = io.open("$home/ask.taken")
    local id, mode = file:read("*a"):match("(%S+) (%S+)")
    file:close()
    local why = require("themespace-alone").wear(id, mode)
    if why then wezterm.log_error(why) end
    wezterm.reload_configuration()
  end
  local said = io.open("$home/said.new", "w")
  said:write(tostring(window:effective_config().resolved_palette.background))
  said:close()
  os.rename("$home/said.new", "$home/said")
end
if wezterm.gui then
  wezterm.time.call_after(0.3, look)
end
return config
END
back() { grep -qx "$1" "$home/said" 2>/dev/null; }
wear() { echo "$1 ${2:-both}" >"$home/ask.new"; mv "$home/ask.new" "$home/ask"; until_so "not asked" [ ! -e "$home/ask" ]; }
stop() { if [ -n "${pid:-}" ]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi; }
trap 'stop; sleep 0.3; rm -rf "$home" || true' EXIT
start() {
  stop; rm -f "$home/said"
  "$app" start --always-new-process -- sh -c 'while :; do date; sleep 0.2; done' >"$home/log" 2>&1 &
  pid=$!
  until_so "WezTerm didn't start" [ -s "$home/said" ] || { cat "$home/log" >&2; exit 1; }
}
# As a person would. It draws slowly without a graphics card, and reading the settings again closes
# what's open.
keys() { "${PYTHON:-python3}" "$here/tests/keys.py" "$@"; sleep 1; }
pick() { sleep 2; keys ctrl+shift+p; keys "text:ThemeSpace: Themes"; keys Return; keys "text:$1"; keys Return; }

step "nothing changes until a pick"
start; until_so "theirs isn't on" back "#123456"

step "a pick puts it on"
pick dracula; until_so "not put on" back "#282a36"

step "it stays when WezTerm starts again"
start; until_so "not kept" back "#282a36"

step "one for light mode leaves the dark one"
wear catppuccin light; sleep 1; back "#282a36" || fail "the dark one is gone"
grep -q '#eff1f5' "$XDG_STATE_HOME/themespace/wezterm/light.toml" || fail "the light one isn't there"

step "those WezTerm has, and the way back"
wear own:Mine; until_so "not put on" back "#654321"
wear own; until_so "not back" back "#123456"
! grep " ERROR " "$home/log" | grep -v "window manager name" || fail "something went wrong"

step "with the hub, it's the hub's"
wear nord; until_so "not put on" back "#2e3440"
cat >"$hub" <<'END'
#!/bin/sh
echo "$*" >>"$HOME/asked"
[ "$4" = --json ] && echo '{"others":["Zed"],"light":null,"dark":null,"themes":[{"id":"x","name":"From the hub","light":null,"dark":{"background":"#010203","foreground":"#ffffff","surface":"#111111","hover":"#222222","muted":"#888888","accent":"#ff00ff","syntaxString":"#00ff00","syntaxKeyword":"#0000ff","syntaxNumber":"#ff0000"}}]}'
exit 0
END
chmod +x "$hub"; echo "$hub" >"$XDG_DATA_HOME/themespace/program"
pick "from the"
until_so "not asked" grep -qx "pick --app wezterm x --mode both" "$home/asked"
until_so "the old pick is kept" back "#123456"

step "a hub without WezTerm, and none"
printf '#!/bin/sh\nexit 3\n' >"$hub"; pick dracula; until_so "not put on" back "#282a36"
rm "$hub"; pick nord; until_so "not put on" back "#2e3440"
echo "All passed, in $("$app" --version)."
