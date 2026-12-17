#!/usr/bin/env bash

# Apply the GNOME settings that stow can't manage (they live in dconf).
# Safe to run several times.

set -o errexit
set -o pipefail
set -o nounset

WM=org.gnome.desktop.wm.keybindings
SHELL_KEYS=org.gnome.shell.keybindings
MEDIA_KEYS=org.gnome.settings-daemon.plugins.media-keys

GHOSTTY=com.mitchellh.ghostty.desktop
FIREFOX=firefox_firefox.desktop

# 4 fixed workspaces, so Super+1..4 always has a target.
gsettings set org.gnome.mutter dynamic-workspaces false
gsettings set org.gnome.desktop.wm.preferences num-workspaces 4

# Free Ctrl+Alt+arrows for Ghostty split navigation.
gsettings set $WM switch-to-workspace-left "['<Super>Page_Up', '<Super>KP_Prior', '<Super><Alt>Left']"
gsettings set $WM switch-to-workspace-right "['<Super>Page_Down', '<Super>KP_Next', '<Super><Alt>Right']"
gsettings set $WM switch-to-workspace-up "[]"
gsettings set $WM switch-to-workspace-down "[]"

# Super+1 and Super+3 focus Ghostty and Firefox (switching to their workspace),
# the 1st and 3rd dock apps. Super+2 and Super+4 switch workspace.
# Super+Shift+N moves the current window to workspace N. Alt+N is left to apps
# (tabs).
gsettings set org.gnome.shell favorite-apps \
  "['$GHOSTTY', 'org.gnome.Nautilus.desktop', '$FIREFOX']"
# The Ubuntu Dock has its own Super+N hotkeys.
gsettings set org.gnome.shell.extensions.dash-to-dock hot-keys false
# Without this, Super+1/Super+3 open a new window when the app has none on the
# current workspace, instead of switching to the app's workspace. The Ubuntu
# Dock isolates workspaces if either of these two settings is true.
gsettings set org.gnome.shell.extensions.dash-to-dock isolate-workspaces false
gsettings set org.gnome.shell.app-switcher current-workspace-only false
for i in 1 2 3 4; do
  # Clear them too: the Ubuntu 22.04 dock may keep them despite hot-keys false.
  for key in app-hotkey app-shift-hotkey app-ctrl-hotkey; do
    gsettings set org.gnome.shell.extensions.dash-to-dock $key-$i "[]"
  done
  if [[ $i == 1 || $i == 3 ]]; then
    gsettings set $SHELL_KEYS switch-to-application-$i "['<Super>$i']"
    gsettings set $WM switch-to-workspace-$i "[]"
  else
    gsettings set $SHELL_KEYS switch-to-application-$i "[]"
    gsettings set $WM switch-to-workspace-$i "['<Super>$i']"
  fi
  gsettings set $WM move-to-workspace-$i "['<Super><Shift>$i']"
done

# No custom shortcuts.
dconf reset -f /org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/
gsettings set $MEDIA_KEYS custom-keybindings "[]"
