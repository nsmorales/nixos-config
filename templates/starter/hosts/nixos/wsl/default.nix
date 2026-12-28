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

    # USB passthrough for devices like Arduino boards.
    # Enables the usbip client, udev, and usbip-auto-attach@<busid> services
    # (set wsl.usbip.autoAttach = [ "<busid>" ] to re-attach at boot).
    # Boards must first be bound/attached on the Windows side:
    #   usbipd bind --hardware-id <VID:PID>     (admin PowerShell)
    #   usbipd attach --wsl --hardware-id <VID:PID>
    usbip.enable = true;
  };

  # Puerto Rico (Atlantic Standard Time, UTC-4, no DST)
  time.timeZone = "America/Puerto_Rico";

  # Must match the flake output nixosConfigurations.nixos-wsl so that
  # `nixos-rebuild switch --flake .` targets this machine automatically.
  networking.hostName = "nixos-wsl";

  # Pre-flight guard: refuse to activate this WSL configuration on bare metal.
  system.activationScripts.preventBareMetal.text = ''
    if ! grep -qi "microsoft" /proc/version; then
      echo "ERROR: Refusing to activate the WSL configuration on bare metal!"
      echo "       Use 'nixos-rebuild switch --flake .' (hostname nixos-desktop) instead."
      exit 1
    fi
  '';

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

  # udev rules for Arduino boards and the USB-serial bridges used on
  # clones/third-party boards. Nixpkgs ships no arduino udev-rules package,
  # so define them inline. Without these, arduino-cli board list/upload
  # would fail with permission errors (udev assigns ttyUSB/ttyACM nodes to
  # the dialout group; the extra rules also make them world-writable).
  services.udev.extraRules = ''
    # Official Arduino boards (Arduino LLC 2341, arduino.org 2a03)
    SUBSYSTEMS=="usb", ATTRS{idVendor}=="2341", MODE:="0666", GROUP:="dialout"
    SUBSYSTEMS=="usb", ATTRS{idVendor}=="2a03", MODE:="0666", GROUP:="dialout"
    # Silicon Labs CP210x (many ESP32/ESP8266 boards)
    SUBSYSTEMS=="usb", ATTRS{idVendor}=="10c4", MODE:="0666", GROUP:="dialout"
    # WCH CH340/CH341/CH9102 (cheap clones)
    SUBSYSTEMS=="usb", ATTRS{idVendor}=="1a86", MODE:="0666", GROUP:="dialout"
    # FTDI FT232
    SUBSYSTEMS=="usb", ATTRS{idVendor}=="0403", MODE:="0666", GROUP:="dialout"
    # Prolific PL2303
    SUBSYSTEMS=="usb", ATTRS{idVendor}=="067b", MODE:="0666", GROUP:="dialout"
    # STMicroelectronics STM32 virtual COM port
    SUBSYSTEMS=="usb", ATTRS{idVendor}=="0483", MODE:="0666", GROUP:="dialout"
  '';

  users.users.${user} = {
    isNormalUser = true;
    # dialout: access serial ports (/dev/ttyUSB*, /dev/ttyACM*) for Arduino boards
    extraGroups = [ "wheel" "docker" "dialout" ];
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
    arduino-cli # Arduino development CLI
  ];

  # WSL doesn't use a traditional init, systemd is managed by NixOS-WSL
  system.stateVersion = "26.05";
}
