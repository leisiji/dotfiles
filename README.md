# My dotfiles

My dotfiles for Arch linux.

## Installation

I'm using stow to manage my dotfiles.

Minimal development on terminal:

```bash
sudo pacman -S \
    zsh fzf universal-ctags duf dust global glow rust-analyzer gopls \
    jq bat ripgrep fd eza hexyl lazygit yazi zoxide bottom starship atuin \
    cmake-language-server stylua clang tmux bear \
    neovim bun termusic
cargo install tree-sitter-cli emmylua_ls emmylua_formatter \
    emmylua_check emmylua_doc_cli mddog
# cargo install makefile-lsp
go install github.com/owenrumney/make-ls/cmd/make-ls@latest

ya pkg install
```

language-server, linter, formatter

```bash
bun add --global \
    bash-language-server vim-language-server \
    markdownlint-cli2 pyright typescript git-split-diffs \
    typescript-language-server vscode-json-languageserver hunkdiff
cd $HOME/.bun/bin/ && ls | xargs sed -i "1s/\/usr\/bin\/env node/\/usr\/bin\/env bun/"

paru -S \
    kotlin-language-server \
    groovy-language-server-git \
    jdtls bun \
    google-java-format
```

Chinese input method:

```bash
sudo pacman -S fcitx5-im fcitx5-rime fcitx5-chinese-addons
# font: https://github.com/subframe7536/maple-font
```

Plugin Manager:

```bash
# packer.nvim
mkdir -p ~/.local/share/nvim/lazy/
git clone https://github.com/folke/lazy.nvim.git \
    ~/.local/share/nvim/lazy/lazy.nvim/
```

herdr plugin

```bash
herdr plugin install hitaishi2222/herdr-fingers
```

## Hunk on Termux (Android)

Android's bionic libc cannot load OpenTUI's native library, so install the Linux arm64
Hunk build through Bun and run it with Termux's glibc runtime.

```bash
pkg install -y glibc-repo
pkg install -y glibc-runner

bun add -g hunkdiff
# Bun skips linux optional dependencies on Android, so name the platform explicitly.
bun add -g hunkdiff-linux-arm64 --os=linux --cpu=arm64 --libc=glibc

HUNK_BIN="$HOME/.bun/install/global/node_modules/hunkdiff-linux-arm64/bin/hunk"
# Only set the interpreter: --set-rpath makes the Bun binary segfault.
env -u LD_PRELOAD "$PREFIX/glibc/bin/patchelf" \
    --set-interpreter "$PREFIX/glibc/lib/ld-linux-aarch64.so.1" \
    "$HUNK_BIN"

cat > "$PREFIX/bin/hunk" <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
# Runs the Linux arm64 Hunk build, which needs Termux's glibc runtime on Android.
# Android's bionic libc cannot load OpenTUI's native library.
unset LD_PRELOAD
exec "$HOME/.bun/install/global/node_modules/hunkdiff-linux-arm64/bin/hunk" "$@"
EOF
chmod 755 "$PREFIX/bin/hunk"
```

software can also be downloaded from below links:

- [fzf](https://github.com/junegunn/fzf/releases)
- [duf](https://github.com/muesli/duf/releases)
- [ripgrep](https://github.com/BurntSushi/ripgrep/releases)
- [fd](https://github.com/sharkdp/fd/releases)
- [eza](https://github.com/eza-community/eza/releases)
- [yazi](https://github.com/sxyazi/yazi/releases/)
- [zoxide](https://github.com/ajeetdsouza/zoxide/releases)
- [starship](https://github.com/starship/starship/releases)
- [neovim](https://github.com/neovim/neovim/releases)
- [tmux](https://github.com/kiyoon/tmux-appimage/releases)
- [clang](https://github.com/llvm/llvm-project/releases)
- [patchelf](https://github.com/NixOS/patchelf/releases/)
