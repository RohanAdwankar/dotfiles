# Mac restore

Personal/developer setup for an Apple Silicon Mac. Run `bash macos.sh` from this checkout, from any working directory. Homebrew and the command-line developer tools are installed when needed.

After publishing this revision, the standalone entry point is:

```sh
bash <(curl -fsSL https://raw.githubusercontent.com/RohanAdwankar/dotfiles/work/macos.sh)
```

The script installs the Brewfile software, restores the exact saved Neovim configuration and its plugins/language servers, builds the Cargo template helper, restores the personal shell from `.zshrc`, rebuilds the mouse-button desktop switcher, starts it at login, recreates the nvim/grafview Finder apps, and applies keyboard, mouse/trackpad, Terminal, Finder and Dock preferences. An existing edited Neovim/template checkout is preserved and stops the restore rather than being overwritten. The previous shell config is saved once as `~/.zshrc.before-restore`.

If only `macos.sh` is downloaded, it fetches the `work` branch into `~/dotfiles` and continues. Reruns use that checkout. Failed downloads do not leave a partial checkout behind. This route uses the published branch, not unpushed local changes.

## Manual approvals

- macOS may request an administrator password for Homebrew or app installation.
- Grant **Thumbwheel Desktops** Accessibility access when prompted, then relaunch it. Security permissions cannot be transferred from this Mac.
- Sign into your apps normally. Logins, tokens, SSH keys, browser sessions and company-managed software/configuration are excluded.
- Sign into the Mac App Store with your personal Apple Account before running; the final step restores GarageBand, iMovie, Keynote, Numbers and Pages through that account. Purchases/subscriptions are not copied from the old Mac.
- Some input/appearance changes require logout/login. Terminal is not restarted while the restore runs.

The existing work-Mac `~/.zshrc` remains unchanged as a regular file. The personal configuration is tracked as `.zshrc` in this repository and is linked into place only when the restore runs. `gitconfig` contains only the personal Git identity; it is included without replacing other Git settings.

## Saved sources

The shell uses installed commands instead of development/build folders: `nvim` comes from Homebrew, `newts`/`tmuxtui` from Cargo, `codex` from npm, and `cargo-init-rohan` from the pinned source installed by `macos.sh`. Python's command directory is supplied by the Brewfile's `python@3.14`. No old `bridge/.env`, private secrets file, deleted checkout, NVM directory or machine-specific username is required to start the restored shell.

`sources.env` pins the active `feature/recursive-vim` configuration and Cargo-template revision. The mouse helper source and preferences are included here. `wmux` is preserved as its existing signed Apple Silicon executable because its local source checkout was discarded; it only links to the macOS system library. Glean, Slack search and VPN/security software are excluded.

Personal apps include Chrome, Codex, Claude Code, Docker Desktop, GitHub Desktop, Slack, Tailscale, VS Code, LibreOffice and ngrok. Fira Code Nerd Font is installed before applying the saved Terminal profiles.

This restores software/configuration, not personal documents or an entire disk image. Display arrangements, Touch ID, Apple Pay and account/security approvals belong to the new hardware and are not copied.

## Validation

`uv run --no-project python tests/restore.py` exercises a new home, reruns, a standalone payload download, dirty-checkout protection and typed preference merging without installing software or changing the real preferences. A separate clean Neovim profile was restored against the pinned revision and verified against its plugin lockfile and language-server binaries. This has not been run on a freshly erased physical Mac.
