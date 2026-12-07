#!/bin/bash
set -euo pipefail

[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] || {
  echo 'This restore targets Apple Silicon Macs.' >&2; exit 1;
}
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
if [[ ! -f "$root/Brewfile" ]]; then
  root="$HOME/dotfiles"
  if [[ -f "$root/macos.sh" && -f "$root/Brewfile" ]]; then
    exec /bin/bash "$root/macos.sh"
  fi
  [[ ! -e "$root" ]] || { echo "Preserving existing $root; it is not a restore checkout." >&2; exit 1; }
  download="$(mktemp -d)"
  trap 'rm -rf "$download"' EXIT
  mkdir "$download/payload"
  curl -fsSL https://codeload.github.com/RohanAdwankar/dotfiles/tar.gz/refs/heads/work |
    tar -xz --strip-components=1 -C "$download/payload"
  [[ -f "$download/payload/macos.sh" && -f "$download/payload/Brewfile" ]]
  mv "$download/payload" "$root"
  rm -rf "$download"
  trap - EXIT
  exec /bin/bash "$root/macos.sh"
fi
if ! command -v brew >/dev/null; then
  if [[ -x /opt/homebrew/bin/brew ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  else
    NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    eval "$(/opt/homebrew/bin/brew shellenv)"
  fi
fi
eval "$(brew shellenv)"
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$HOME/go/bin:/opt/homebrew/opt/python@3.14/libexec/bin:$PATH"
brew bundle install --file="$root/Brewfile"
if [[ ! -d "$root/.git" ]]; then
  git -C "$root" init --initial-branch=work
  git -C "$root" remote add origin https://github.com/RohanAdwankar/dotfiles.git
  git -C "$root" fetch origin work
  git -C "$root" reset --mixed origin/work
  git -C "$root" branch --set-upstream-to=origin/work work
fi

source "$root/sources.env"
if ! git config --global --get-all include.path | grep -Fxq "$root/gitconfig"; then
  git config --global --add include.path "$root/gitconfig"
fi
checkout() {
  local url="$1" revision="$2" dest="$3"
  if [[ -e "$dest" ]]; then
    [[ -d "$dest/.git" ]] || { echo "$dest is not a Git checkout." >&2; exit 1; }
    [[ -z "$(git -C "$dest" status --porcelain)" ]] || {
      echo "Preserving local changes in $dest; commit or move them before restoring." >&2; exit 1;
    }
    [[ "$(git -C "$dest" remote get-url origin)" == "$url" ]] || {
      echo "Unexpected repository in $dest." >&2; exit 1;
    }
  else
    git clone --no-checkout "$url" "$dest"
  fi
  git -C "$dest" fetch origin "$revision"
  git -C "$dest" checkout --detach "$revision"
}
mkdir -p "$HOME/.config" "$HOME/.local/bin" "$HOME/Applications" "$HOME/scratch"
checkout "$NVIM_URL" "$NVIM_REVISION" "$HOME/.config/nvim"
checkout "$RUST_TEMPLATE_URL" "$RUST_TEMPLATE_REVISION" "$HOME/rohanrust"
cargo install --locked --path "$HOME/rohanrust" --root "$HOME/.local"
nvim --headless -u "$HOME/.config/nvim/init.lua" --cmd 'set loadplugins' -l "$root/restore-nvim.lua"
sh "$HOME/.config/nvim/macos/finder-app/install.sh"

if [[ -e "$HOME/.zshrc" || -L "$HOME/.zshrc" ]]; then
  if ! cmp -s "$root/.zshrc" "$HOME/.zshrc" && [[ ! -e "$HOME/.zshrc.before-restore" ]]; then
    cp -L "$HOME/.zshrc" "$HOME/.zshrc.before-restore"
  fi
  rm -f "$HOME/.zshrc"
fi
ln -s "$root/.zshrc" "$HOME/.zshrc"
install -m 755 "$root/bin/arm64/wmux" "$HOME/.local/bin/wmux"
osacompile -s -o "$HOME/Applications/grafview.app" "$root/apps/grafview.applescript"

app="$HOME/Applications/Thumbwheel Desktops.app"
mkdir -p "$app/Contents/MacOS" "$HOME/Library/LaunchAgents"
swiftc -O "$root/mouse/thumbwheel-desktops.swift" -o "$app/Contents/MacOS/thumbwheel-desktops"
cp "$root/mouse/Info.plist" "$app/Contents/Info.plist"
codesign --force --sign - "$app"
agent="$HOME/Library/LaunchAgents/local.thumbwheel-desktops.plist"
cat > "$agent" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>local.thumbwheel-desktops</string>
<key>ProgramArguments</key><array><string>/usr/bin/open</string><string>-g</string>
<string>__APP__</string></array><key>RunAtLoad</key><true/>
</dict></plist>
PLIST
/usr/libexec/PlistBuddy -c "Set :ProgramArguments:2 $app" "$agent"
launchctl bootout "gui/$(id -u)/local.thumbwheel-desktops" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$agent"
swift "$root/restore-preferences.swift" "$root/preferences"
defaults write com.apple.PowerChime ChimeOnNoHardware -bool true
killall Dock Finder 2>/dev/null || true
brew bundle install --file="$root/AppStore.Brewfile"
printf '\nRestore complete. Sign into your apps and grant Thumbwheel Desktops Accessibility access.\n'
printf 'No company credentials, browser sessions, SSH keys, or workspaces were copied.\n'
