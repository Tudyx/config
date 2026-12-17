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

# Ghostty lives on workspace 1 and Firefox on workspace 3: the auto-move-windows
# extension opens their windows there.
gnome-extensions enable auto-move-windows@gnome-shell-extensions.gcampax.github.com
dconf write /org/gnome/shell/extensions/auto-move-windows/application-list \
  "['$GHOSTTY:1', '$FIREFOX:3']"

# The dock order matters: GNOME's switch-to-application-N targets the Nth dock
# app. Ghostty is 1st and Firefox 3rd, matching their workspaces.
gsettings set org.gnome.shell favorite-apps \
  "['$GHOSTTY', 'org.gnome.Nautilus.desktop', '$FIREFOX']"

# Super+Shift+N moves the current window to workspace N, leaving Alt+N to apps
# (tabs). Super+1 and Super+3 focus Ghostty and Firefox (launching them if
# needed). Focusing the app, rather than only switching to its workspace, also
# moves the keyboard focus when it was on another monitor. Super+2 and Super+4
# only switch workspace. The Ubuntu Dock has its own Super+N hotkeys: turn them
# off so GNOME's shortcuts apply.
gsettings set org.gnome.shell.extensions.dash-to-dock hot-keys false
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
