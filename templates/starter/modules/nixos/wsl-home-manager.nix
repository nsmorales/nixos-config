{ config, pkgs, lib, ... }:

let
  user = "nmorales";
  shared-files = import ../shared/files.nix { inherit config pkgs; };

  # Copy stdin to the Windows clipboard without WSLg: pipes UTF-16LE (with a
  # BOM, so clip.exe doesn't decode stdin with the legacy console codepage
  # and mangle non-ASCII) into clip.exe through WSL interop. Used by tmux as
  # a fallback for terminals without OSC 52 support.
  wsl-clipboard = pkgs.writeShellScriptBin "wsl-clipboard" ''
    { printf '\377\376'; ${pkgs.glibc.bin}/bin/iconv -f UTF-8 -t UTF-16LE; } \
      | /mnt/c/Windows/System32/clip.exe
  '';
in
{
  # Shared programs (zsh+omz+p10k, git, vim, ghostty, tmux, ssh)
  imports = [ ../shared/home-manager.nix ];

  # Attach to tmux when WSL launches a shell.
  # Skips nested shells inside tmux and non-interactive shells.
  # Attach-first so extra terminal tabs never race the server startup —
  # tmux-continuum silently disables auto-saving when it sees multiple
  # tmux processes (clients included) while the server is starting.
  # mkAfter so this runs after oh-my-zsh and plugins are initialized.
  programs.zsh.initContent = lib.mkAfter ''
    if [[ -z "$TMUX" && $- == *i* ]]; then
      exec tmux attach -t default 2>/dev/null || exec tmux new-session -A -s default
    fi
  '';

  # Run the tmux server as a systemd user service so it starts at WSL boot
  # (users.users.<name>.linger keeps user@1000 alive) with zero clients
  # attached. That keeps tmux-continuum's "another server" heuristic happy
  # (auto-save and auto-restore enable correctly), and the server survives
  # opening/closing terminal windows and individual session churn.
  systemd.user.services.tmux-server = {
    Unit.Description = "tmux server";
    Install.WantedBy = [ "default.target" ];
    Service = {
      Type = "forking";
      ExecStart = "${pkgs.tmux}/bin/tmux -u new-session -A -d -s default";
      ExecStop = "${pkgs.tmux}/bin/tmux kill-server";
      Restart = "always";
      RestartSec = "2";
    };
  };

  # Keep the server alive when the last session exits, so shells can always
  # re-attach instead of starting a competing server themselves.
  programs.tmux.extraConfig = lib.mkAfter ''
    # Persist the tmux server even when the last session closes
    set -g exit-empty off

    # --- Clipboard: NixOS -> Windows ---
    # tmux's own copies (mouse select, y) only emit OSC 52 to the outer
    # terminal when set-clipboard is 'on'; the default 'external' only
    # forwards clipboard requests from programs running INSIDE tmux. Windows
    # Terminal (>= 1.17) applies OSC 52 to the Windows clipboard, so this is
    # the primary path and needs no external tools.
    set -s set-clipboard on

    # Fallback for terminals without OSC 52: pipe copies to clip.exe.
    # Also overrides tmux-yank's auto-detection, which finds no usable tool
    # in the tmux server's headless systemd environment (no DISPLAY /
    # WAYLAND_DISPLAY), leaving the Windows clipboard untouched.
    set -s copy-command "${wsl-clipboard}/bin/wsl-clipboard"
    set -g @override_copy_command "${wsl-clipboard}/bin/wsl-clipboard"

    # OpenCode TUI clipboard: OpenTUI's native Wayland host-clipboard write
    # needs the WSLg compositor env, which the headless tmux server doesn't
    # have. Without these, OpenCode's only copy route is OSC 52 (DCS-wrapped
    # for tmux) and nothing reaches the Windows clipboard.
    set-environment -g WAYLAND_DISPLAY "wayland-0"
    set-environment -g DISPLAY ":0"

    # Let OpenCode's DCS-wrapped OSC 52 sequences pass through tmux to the
    # outer terminal (used by terminals that support OSC 52, e.g. Ghostty).
    set -g allow-passthrough on
  '';

  home = {
    enableNixpkgsReleaseCheck = false;
    username = user;
    homeDirectory = "/home/${user}";
    packages = [ wsl-clipboard ] ++ pkgs.callPackage ./packages.nix { };
    file = shared-files;
    stateVersion = "26.05";
  };
}
