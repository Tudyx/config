#!/usr/bin/env bash
# Install / update / uninstall Ghostty (community AppImage) on Ubuntu (22.04 and newer).
# Source: https://github.com/pkgforge-dev/ghostty-appimage
#
# Usage:
#   scripts/install_ghostty_appimage.sh              install or update to latest
#   scripts/install_ghostty_appimage.sh --no-sudo    skip system-wide terminfo (no sudo)
#   scripts/install_ghostty_appimage.sh --uninstall  remove everything this script installed
set -euo pipefail

REPO="pkgforge-dev/ghostty-appimage"
APP_ID="com.mitchellh.ghostty"
OPT_DIR="$HOME/.local/opt/ghostty"
APPIMAGE="$OPT_DIR/Ghostty.AppImage"
VERSION_FILE="$OPT_DIR/VERSION"
BIN_LINK="$HOME/.local/bin/ghostty"
SHARE="$HOME/.local/share"
DESKTOP_FILE="$SHARE/applications/$APP_ID.desktop"

USE_SUDO=1
ACTION=install
for arg in "$@"; do
  case "$arg" in
    --no-sudo)   USE_SUDO=0 ;;
    --uninstall) ACTION=uninstall ;;
    -h|--help)   sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

refresh_caches() {
  command -v update-desktop-database >/dev/null && update-desktop-database -q "$SHARE/applications" 2>/dev/null || true
  command -v gtk-update-icon-cache  >/dev/null && gtk-update-icon-cache -q -t -f "$SHARE/icons/hicolor" 2>/dev/null || true
}

uninstall() {
  log "Removing Ghostty AppImage install"
  rm -rf "$OPT_DIR"
  rm -f "$BIN_LINK" "$DESKTOP_FILE" \
        "$SHARE/terminfo/x/xterm-ghostty" "$SHARE/terminfo/g/ghostty" \
        "$SHARE/fish/vendor_completions.d/ghostty.fish" \
        "$SHARE/bash-completion/completions/ghostty" \
        "$SHARE/zsh/site-functions/_ghostty"
  find "$SHARE/icons/hicolor" -name "$APP_ID.png" -delete 2>/dev/null || true
  if [[ $USE_SUDO == 1 && -e /usr/share/terminfo/x/xterm-ghostty ]] \
     && ! dpkg -S /usr/share/terminfo/x/xterm-ghostty >/dev/null 2>&1; then
    log "Removing system-wide terminfo (sudo)"
    sudo rm -f /usr/share/terminfo/x/xterm-ghostty /usr/share/terminfo/g/ghostty
  fi
  refresh_caches
  log "Done. Your config in ~/.config/ghostty was left untouched."
}

[[ $ACTION == uninstall ]] && { uninstall; exit 0; }

# --- Checks ------------------------------------------------------------------
for cmd in curl install find sed; do
  command -v "$cmd" >/dev/null || die "'$cmd' is required"
done

case "$(uname -m)" in
  x86_64)        ARCH=x86_64 ;;
  aarch64|arm64) ARCH=aarch64 ;;
  *) die "Unsupported architecture: $(uname -m)" ;;
esac

# The AppImage runtime mounts itself via FUSE (fusermount3 or fusermount).
# Ubuntu 22.04 desktop ships fuse3; install it if it is missing.
if ! command -v fusermount3 >/dev/null && ! command -v fusermount >/dev/null; then
  if [[ $USE_SUDO == 1 ]]; then
    log "Installing fuse3 (needed to run AppImages)"
    sudo apt-get update -qq && sudo apt-get install -y fuse3
  else
    warn "No fusermount found; the AppImage will be slower (extract-and-run fallback). Install 'fuse3' to fix."
  fi
fi

# --- Find latest release -----------------------------------------------------
log "Checking latest release of $REPO"
API_JSON="$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest")" \
  || die "Could not reach GitHub API"
# Parse with sed only (no early-closing pipes, which break under pipefail)
TAG="$(sed -nE '0,/"tag_name"/s/.*"tag_name": *"([^"]+)".*/\1/p' <<<"$API_JSON")"
URL="$(sed -nE "s/.*\"browser_download_url\": *\"(https[^\"]+-${ARCH}\.AppImage)\".*/\1/p" <<<"$API_JSON" | sed -n 1p)"
[[ -n $TAG && -n $URL ]] || die "Could not find an $ARCH AppImage in the latest release"

if [[ -x $APPIMAGE && -f $VERSION_FILE && "$(cat "$VERSION_FILE")" == "$TAG" ]]; then
  log "Ghostty $TAG is already installed; refreshing integration files only"
  NEED_DOWNLOAD=0
else
  NEED_DOWNLOAD=1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# --- Download ----------------------------------------------------------------
mkdir -p "$OPT_DIR" "$HOME/.local/bin"
if [[ $NEED_DOWNLOAD == 1 ]]; then
  log "Downloading Ghostty $TAG ($ARCH)"
  curl -fL --progress-bar -o "$TMP/Ghostty.AppImage" "$URL"
  [[ "$(od -An -c -N4 "$TMP/Ghostty.AppImage" | tr -d ' ')" == '177ELF' ]] || die "Downloaded file is not an AppImage"
  install -m 755 "$TMP/Ghostty.AppImage" "$APPIMAGE"
  echo "$TAG" > "$VERSION_FILE"
fi
ln -sf "$APPIMAGE" "$BIN_LINK"

# --- Extract integration files -----------------------------------------------
log "Extracting terminfo, icons, desktop entry and completions"
( cd "$TMP" && "$APPIMAGE" --appimage-extract >/dev/null 2>&1 ) \
  || die "Failed to extract the AppImage"
ROOT="$TMP/squashfs-root"
[[ -d $ROOT/share ]] || die "Unexpected AppImage layout (no share/ dir)"

# terminfo (fixes "Error opening terminal: xterm-ghostty", e.g. with sudo)
for f in x/xterm-ghostty g/ghostty; do
  [[ -f $ROOT/share/terminfo/$f ]] && install -Dm644 "$ROOT/share/terminfo/$f" "$SHARE/terminfo/$f"
done
if [[ $USE_SUDO == 1 ]]; then
  if dpkg -S /usr/share/terminfo/x/xterm-ghostty >/dev/null 2>&1; then
    log "System terminfo for xterm-ghostty is already provided by a package"
  else
    log "Installing terminfo system-wide so 'sudo' works (sudo)"
    sudo install -Dm644 "$ROOT/share/terminfo/x/xterm-ghostty" /usr/share/terminfo/x/xterm-ghostty
    [[ -f $ROOT/share/terminfo/g/ghostty ]] && \
      sudo install -Dm644 "$ROOT/share/terminfo/g/ghostty" /usr/share/terminfo/g/ghostty
  fi
fi

# Icons
( cd "$ROOT/share/icons" && find hicolor -name "$APP_ID.png" ) | while read -r icon; do
  install -Dm644 "$ROOT/share/icons/$icon" "$SHARE/icons/$icon"
done

# Desktop entry: point Exec/TryExec at the AppImage, drop AppImage-only keys
install -Dm644 "$ROOT/$APP_ID.desktop" "$DESKTOP_FILE"
sed -i -E \
  -e "s|^TryExec=.*|TryExec=$APPIMAGE|" \
  -e "s|^Exec=ghostty|Exec=$APPIMAGE|" \
  -e '/^X-AppImage-/d' \
  "$DESKTOP_FILE"

# Shell completions
[[ -f $ROOT/share/fish/vendor_completions.d/ghostty.fish ]] && \
  install -Dm644 "$ROOT/share/fish/vendor_completions.d/ghostty.fish" "$SHARE/fish/vendor_completions.d/ghostty.fish"
[[ -f $ROOT/share/bash-completion/completions/ghostty.bash ]] && \
  install -Dm644 "$ROOT/share/bash-completion/completions/ghostty.bash" "$SHARE/bash-completion/completions/ghostty"
[[ -f $ROOT/share/zsh/site-functions/_ghostty ]] && \
  install -Dm644 "$ROOT/share/zsh/site-functions/_ghostty" "$SHARE/zsh/site-functions/_ghostty"

refresh_caches

# --- Done --------------------------------------------------------------------
log "Ghostty $TAG installed: $APPIMAGE"
"$APPIMAGE" +version 2>/dev/null | sed -n 1p || true
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) warn "~/.local/bin is not in your PATH. Log out and back in, or add it to your shell config." ;;
esac
echo "Run this script again any time to update."
