#!/bin/sh
# Tries the plugin in the real WezTerm, in a home of its own: tests/run.sh [wezterm]
# It needs a display, which can be one that nobody sees: xvfb-run -a tests/run.sh
# ONLY=picks, ONLY=tabs or ONLY=hub does a part, so they can run at once, each with a display of its own.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
home=$(mktemp -d)
export HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" XDG_STATE_HOME="$home/.local/state" XDG_CACHE_HOME="$home/.cache"
mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME/themespace"
hub="$home/hub"
# Nothing here can reach the real website.
export http_proxy=http://127.0.0.1:1 https_proxy=http://127.0.0.1:1 no_proxy=127.0.0.1 THEMESPACE_SERVER=http://127.0.0.1:1
site=""
step() { echo "- $1"; }
fail() { cat "$home/site.log" >&2 2>/dev/null || true; grep -v "window manager name" "$home/log" >&2 || true; cat "$home/screen" "$home/asked" "$home/said" "$XDG_STATE_HOME/themespace/wezterm/pick.json" >&2 || true; echo "FAILED: $1" >&2; exit 1; }
same() { [ "$1" = "$2" ] || fail "\"$1\" is not \"$2\""; }
# Up to 15 seconds, as it starts slowly on a busy computer, for what an app does in its own time.
until_so() {
  what=$1; shift
  for _ in $(seq 150); do if "$@"; then return; fi; sleep 0.1; done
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
-- More than one of it can be there for a moment, so each has files of its own.
local mine = "." .. math.random(1000000)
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
  local said = io.open("$home/said" .. mine, "w")
  said:write(tostring(window:effective_config().resolved_palette.background))
  said:close()
  local ok, text = pcall(function() return window:active_pane():get_lines_as_text() end)
  said = io.open("$home/screen" .. mine, "w")
  said:write(ok and text or "")
  said:close()
  os.rename("$home/screen" .. mine, "$home/screen")
  os.rename("$home/said" .. mine, "$home/said")
end
if wezterm.gui then
  wezterm.time.call_after(0.3, look)
end
return config
END
back() { grep -qx "$1" "$home/said" 2>/dev/null; }
wear() { echo "$1 ${2:-both}" >"$home/ask.new"; mv "$home/ask.new" "$home/ask"; until_so "not asked" [ ! -e "$home/ask" ]; }
stop() { if [ -n "${pid:-}" ]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi; }
trap 'stop; [ -z "$site" ] || kill "$site"; sleep 0.3; rm -rf "$home" || true' EXIT
start() {
  stop; rm -f "$home/said"
  "$app" start --always-new-process -- sh -c 'while :; do date; sleep 0.2; done' >"$home/log" 2>&1 &
  pid=$!
  until_so "WezTerm didn't start" [ -s "$home/said" ] || { cat "$home/log" >&2; exit 1; }
}
# As a person would. It draws slowly without a graphics card, and reading the settings again closes
# what's open.
keys() { "${PYTHON:-python3}" "$here/tests/keys.py" "$@"; sleep 0.4; }
# The first list is the tabs, and its first row has every theme.
pick() { menu; shows "All · " || row; until_so "no themes" shows "All · "; row "$1"; }
menu() { sleep 2; keys ctrl+shift+p; sleep 0.6; keys "text:ThemeSpace: Themes"; sleep 0.6; keys Return; until_so "no list" shows "Find:"; }
# Enter once what's typed is there, or on the first row.
row() {
  if [ -n "${1:-}" ]; then until_so "no list" shows "Find:"; keys "text:$1"; until_so "not typed: $1" shows "Find: $1"; fi
  keys Return; sleep 0.4
}
# What someone types on a line of its own, once that's there.
answer() { until_so "no question" shows "$1"; sleep 0.3; keys "text:$2" Return; }
shows() { grep -qF -- "$1" "$home/screen"; }
hides() { ! shows "$1"; }
# A step back is there once the first list is, and only then can something be typed into it.
tabs() { until_so "no way back" shows " · Esc closes"; }
site() {
  python3 "$here/tests/site.py" "$home" "$here/data/themes.tsv" >"$home/port" 2>"$home/site.log" & site=$!
  until_so "no website" [ -s "$home/port" ]
  : >"$home/asked"; export THEMESPACE_SERVER="http://127.0.0.1:$(cat "$home/port")"
}
# It draws a little later than it says what's there.
shot() { [ -z "${SHOTS:-}" ] || { sleep 1.5; import -window root "$SHOTS/wezterm-$1.png"; }; }

part() { [ "${ONLY:-$1}" = "$1" ]; }

if part picks; then

step "nothing changes until a pick"
start; until_so "theirs isn't on" back "#123456"

step "a pick puts it on"
# Its name can be typed right away, as every theme is under the tabs.
menu; row dracula; until_so "not put on" back "#282a36"

step "it stays when WezTerm starts again"
start; until_so "not kept" back "#282a36"

step "one for light mode leaves the dark one"
wear catppuccin light; until_so "the light one isn't there" grep -q '#eff1f5' "$XDG_STATE_HOME/themespace/wezterm/light.toml"
sleep 1; until_so "the dark one is gone" back "#282a36"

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
rm "$XDG_DATA_HOME/themespace/program"; wear own; until_so "not back" back "#123456"
fi

if part tabs; then
asked() { [ "$(wc -l <"$home/asked")" = "$1" ]; }
step "each tab"
site; start; menu
shot tabs
for tab in "Favorites     0" "Mine          1" "Official      661" "Community" "Collections   30" "Import"; do shows "$tab" || fail "no $tab"; done
row; until_so "All isn't open" shows "All · "; shows "My own settings" && fail "there's nothing to go back from"
shot all
keys Escape; until_so "no way back" shows "Official      661"
row mine; until_so "Mine isn't open" shows "Mine · 1 of"; shows "Mine  (installed)" || fail "theirs isn't there"
row; until_so "no way back" shows "Official      661"
row collections; until_so "no collections" shows "Gruvbox  (9 themes)"
shot collections
row atelier; until_so "it doesn't open" shows "Atelier · 10 of"; shows "Atelier Cave" || fail "not its themes"
shot collection
asked 0 || fail "it asked when nobody did"

step "only Community asks, and nothing bad comes out of it"
row; until_so "no way back" shows "Gruvbox  (9 themes)"; keys Escape; tabs; row community
until_so "nothing came" shows "Community · 2 themes"
shot community
shows "Moss" || fail "Moss isn't there"
for bad in "A path" "A command" "Two words" "No hex" "Short" "Nothing in it"; do hides "$bad" || fail "it took: $bad"; done
shows "Sly\"'\$(touch" || fail "its name isn't as it's written"
asked 1 || fail "it asked more than once"
row search; answer "an author's name" "moss co"; until_so "no search" shows "Community: moss co · 0 themes"
row search; answer "an author's name" "moss"; until_so "no search" shows "Community: moss · 1 theme"
tail -n 1 "$home/asked" | grep -qx "/api/plugins/wezterm/themes?q=moss" || fail "it sent something else"

step "one from online, worn and starred"
row newest; until_so "not all again" shows "Community · 2 themes"; row sly; until_so "not put on" back "#101112"
[ ! -e "$home/broken-out" ] || fail "it broke out"
menu; shows "Make Sly" || fail "it can't be a favorite"; row "make sly"; until_so "not starred" shows "Favorites     1"

step "imports by code and by link"
row import; answer "its code or link" "K7M2-QX9A, https://themespace.app/themes/kqmx-htzr?x=1"
until_so "not in Mine" shows "Mine · 3 of"; shows "Fern" || fail "the link isn't there"; shows "Moss" || fail "the code isn't there"
row; tabs; row import; answer "its code or link" "nord"; until_so "it says nothing" shows "That isn't a theme's code or link."
row again; answer "its code or link" "BBBBB"; until_so "it says nothing" shows "No theme you can open has the code BBBBB."

step "without internet, they're all still there"
export THEMESPACE_SERVER=http://127.0.0.1:1; start; until_so "not kept" back "#101112"
menu; row favorites; until_so "no favorites" shows "● ★ Sly"
row; tabs; row community; until_so "it doesn't say so" shows "Couldn't reach ThemeSpace."
row again; until_so "it doesn't say so again" shows "Couldn't reach ThemeSpace."
row; tabs; row mine; until_so "not in Mine" shows "Mine · 3 of"; row moss; until_so "not put on" back "#0b1a12"
menu; row "out of mine"; until_so "not taken out" shows "Mine          2"; keys Escape
! grep " ERROR " "$home/log" | grep -v "window manager name" || fail "something went wrong"

wear own; until_so "not back" back "#123456"
fi

if part hub; then
step "with the hub, tabs, stars, import and Community are the hub's"
cat >"$hub" <<'END'
#!/bin/sh
echo "$*" >>"$HOME/told"
c='{"background":"#010203","foreground":"#ffffff","surface":"#111111","hover":"#222222","muted":"#888888","accent":"#ff00ff","syntaxString":"#00ff00","syntaxKeyword":"#0000ff","syntaxNumber":"#ff0000"}'
case $4 in
  --json) echo '{"others":["Zed"],"light":"x","dark":"x","favorites":["y"],"collections":[{"name":"Two of them","themes":["x","y"]}],"themes":[{"id":"x","name":"From the hub","official":true,"mine":false,"light":null,"dark":'$c'},{"id":"y","name":"Their own","official":false,"mine":true,"light":null,"dark":'$c'}]}' ;;
  --online) sleep 2; echo '{"others":[],"themes":[{"id":"--json","name":"An option","light":null,"dark":'$c'},{"id":"k7m2qx9a","name":"Moss","light":null,"dark":'$c'}]}' ;;
  --import) echo '{"others":[],"themes":[{"id":"kqmxhtzr","name":"Fern","light":null,"dark":'$c'}]}' ;;
esac
END
chmod +x "$hub"; echo "$hub" >"$XDG_DATA_HOME/themespace/program"
told() { grep -qxF -- "pick --app wezterm $1" "$home/told"; }
start; menu; shows "also changes Zed" || fail "it doesn't say what else changes"
for tab in "Favorites     1" "Mine          2" "Official      1" "Collections   1"; do shows "$tab" || fail "no $tab"; done
row "make from"; until_so "not starred" shows "Favorites     2"; told "--star -- x" || fail "the hub wasn't told"
row community; until_so "it says nothing" shows "Looking on ThemeSpace…"; until_so "nothing came" shows "Moss"; hides "An option" || fail "an ID can be an option"
row search; answer "an author's name" "-moss"; until_so "the words are an option" told "--online --json -- -moss"; until_so "nothing came" shows "Community: -moss · 1 theme"
row; tabs; row import; answer "its code or link" "-x kqmx-htzr"; until_so "not there" shows "Fern"; told "--import --json -- -x kqmx-htzr" || fail "the hub wasn't told"
row fern; until_so "not picked" told "kqmxhtzr --mode both"

step "only the hub's file, with an old hub"
mkdir "$config/lua"; cp "$here/plugin/themespace-list.lua" "$config/"
printf '%s\n' 'local wezterm = require("wezterm")' 'require("themespace-list")' "$(sed -e '/^local wezterm/d' -e '/plugin.require/d' "$config/wezterm.lua")" >"$config/new.lua"; mv "$config/new.lua" "$config/wezterm.lua"
cat >"$hub" <<'END'
#!/bin/sh
echo "$*" >>"$HOME/told"
[ "$4" = --json ] && echo '{"others":["Zed"],"light":null,"dark":null,"themes":[{"id":"z","name":"From the hub","light":null,"dark":{"background":"#010203","foreground":"#ffffff","surface":"#111111","hover":"#222222","muted":"#888888","accent":"#ff00ff","syntaxString":"#00ff00","syntaxKeyword":"#0000ff","syntaxNumber":"#ff0000"}}]}'
exit 0
END
start; menu; shows "All · 1 of 1" || fail "not the themes"
for gone in Favorites Mine Official Community Collections Import; do hides "$gone" || fail "$gone is there, and that hub doesn't have it"; done
row; until_so "not picked" told "z --mode both"
! grep " ERROR " "$home/log" | grep -v "window manager name" || fail "something went wrong"
fi
echo "All passed, in $("$app" --version)."
