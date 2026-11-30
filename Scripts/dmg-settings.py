# SPDX-License-Identifier: GPL-3.0-or-later
# dmgbuild layout for Custodian's installer disk image. Coordinates must match Scripts/make-dmg-background.swift
# (window 660×420 pt, icon centres). Run through Scripts/make-dmg.sh, which passes:
#   -D app=<Custodian.app> -D background=<background.tiff> -D icon=<Custodian.icns>
import os

app = defines["app"]  # noqa: F821  (injected by dmgbuild)

# Same container as before the designed window: HFS+, LZFSE-compressed, read-only.
format = "ULFO"
filesystem = "HFS+"
files = [app]
symlinks = {"Applications": "/Applications"}
icon = defines["icon"]  # noqa: F821  (the mounted volume's icon on the desktop and in the sidebar)
# Don't set hide_extensions: it stamps a Finder-info flag onto the .app inside the image, and
# `codesign --verify --strict` then fails on every copy of the app. Finder hides ".app" by default anyway.

# Finder window: just the picture and the two icons, no chrome.
background = defines["background"]  # noqa: F821
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
window_rect = ((200, 120), (660, 420))
default_view = "icon-view"
show_icon_preview = False

# Icon view
arrange_by = None
grid_offset = (0, 0)
grid_spacing = 100
label_pos = "bottom"
text_size = 13
icon_size = 128
icon_locations = {
    os.path.basename(app): (170, 196),
    "Applications": (490, 196),
}
