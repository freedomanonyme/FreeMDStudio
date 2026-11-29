# dmgbuild settings for FreeMDStudio (https://dmgbuild.readthedocs.io)
import os.path
app = defines.get("app", "build/FreeMDStudio.app")
files = [app]
symlinks = {"Applications": "/Applications"}
icon_locations = {os.path.basename(app): (160, 200), "Applications": (480, 200)}
background = "dmg/background.tiff"
window_rect = ((200, 120), (640, 400))
icon_size = 112
text_size = 13
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
default_view = "icon-view"
format = "UDZO"
