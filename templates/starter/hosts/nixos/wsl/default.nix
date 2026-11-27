{ config, pkgs, lib, ... }:

let
  user = "nmorales";
in
{
  imports = [
    ../../../modules/shared
    ../../../modules/nixos/zig.nix
  ];

  # Toggleable dev tools (modules/nixos/zig.nix)
  devtools.zig.enable = true;

  # WSL-specific configuration
  wsl = {
    enable = true;
    defaultUser = user;
    startMenuLaunchers = true;
    # Enable WSLg for GUI app support (requires Windows 11 or Win10 with WSLg)
    # GUI apps like firefox can run via WSLg
    # nativeSystemd is always enabled in newer nixos-wsl
  };

  # Puerto Rico (Atlantic Standard Time, UTC-4, no DST)
  time.timeZone = "America/Puerto_Rico";

  # Nix settings (caches, keys, features, users) are defined in modules/shared

  # No bootloader — Windows handles booting
  # No display manager — WSL starts a shell directly
  # No Hyprland/Wayland compositor — WSLg handles GUI

  programs = {
    gnupg.agent.enable = true;
    zsh.enable = true;

    # Run precompiled, non-Nix binaries (e.g. mise-installed tools)
    nix-ld = {
      enable = true;
      libraries = with pkgs; [
        stdenv.cc.cc.lib
        openssl
        zlib
        ncurses
      ];
    };
  };

  # SSH for connecting to WSL from Windows or remote
  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
  };

  users.users.${user} = {
    isNormalUser = true;
    extraGroups = [ "wheel" "docker" ];
    shell = pkgs.zsh;
    # Keep the user manager (user@1000) and its D-Bus session bus running
    # so `switch-to-configuration` and home-manager activation work in WSL,
    # which has no graphical login session.
    linger = true;
  };

  # Docker for development
  virtualisation.docker = {
    enable = true;
    logDriver = "json-file";
  };

  # Fonts (for WSLg GUI apps)
  fonts.packages = import ../../../modules/shared/fonts.nix { inherit pkgs; };

  environment.systemPackages = with pkgs; [
    gitFull
    wget
    curl
  ];

  # WSL doesn't use a traditional init, systemd is managed by NixOS-WSL
  system.stateVersion = "26.05";
}
