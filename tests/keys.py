"""Types into the window that's open: keys.py ctrl+shift+p "text:some words" Return. There's
no window manager to give it the keyboard, so this does."""
import sys
import time

from Xlib import XK, X, display
from Xlib.ext import xtest

NAMES = {"ctrl": "Control_L", "shift": "Shift_L", " ": "space", ":": "colon", "-": "minus", ",": "comma", ".": "period", "/": "slash", "?": "question", "=": "equal"}
SHIFTED = ":?"
screen = display.Display()
for window in reversed(screen.screen().root.query_tree().children):
    size = window.get_geometry()
    if size.width > 100 and window.get_attributes().map_state == X.IsViewable:
        window.set_input_focus(X.RevertToParent, X.CurrentTime)
        screen.sync()
        break
for key in sys.argv[1:]:
    for one in [[c] for c in key[5:]] if key.startswith("text:") else [key.split("+")]:
        names = [NAMES.get(name, name) for name in one]
        if len(one[-1]) == 1 and (one[-1].isupper() or one[-1] in SHIFTED):
            names.insert(0, "Shift_L")
        codes = [screen.keysym_to_keycode(XK.string_to_keysym(name)) for name in names]
        for code in codes:
            xtest.fake_input(screen, X.KeyPress, code)
        for code in reversed(codes):
            xtest.fake_input(screen, X.KeyRelease, code)
        screen.sync()
        time.sleep(0.04)
    time.sleep(0.2)
