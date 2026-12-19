# dmgbuild settings for 岁时 — see scripts/make-dmg.sh
# Window: 640×452 (background is 640×452; ~32 pt is covered by the title bar), background drawn in packaging/dmg-background.html (rendered @1x and @2x).
import os.path

app = defines["app"]
appname = os.path.basename(app)

format = "ULFO"                      # LZFSE, macOS 10.11+
filesystem = "HFS+"
size = None
files = [app]
symlinks = {"应用程序": "/Applications"}
icon = defines.get("icon")           # volume icon
# Hiding the extension adds com.apple.FinderInfo after signing and fails strict verification.

background = defines["bg"]
window_rect = ((200, 140), (640, 452))   # content 640×420 + title bar
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False
include_icon_view_settings = True
arrange_by = None
icon_size = 128
text_size = 12
icon_locations = {
    appname: (145, 225),
    "应用程序": (470, 225),
}
