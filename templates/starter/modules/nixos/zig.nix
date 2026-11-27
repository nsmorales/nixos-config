# Zig compiler as a toggleable tool.
# Per host, flip one flag:
#   devtools.zig.enable = true;   # install
#   devtools.zig.enable = false;  # remove (or just delete the flag)
{ config, lib, pkgs, ... }:

let
  cfg = config.devtools.zig;
in
{
  options.devtools.zig = {
    enable = lib.mkEnableOption "the Zig compiler";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.zig;
      defaultText = lib.literalExpression "pkgs.zig";
      description = ''
        Zig compiler package to install. Pin a specific version by overriding,
        e.g. `pkgs.zig_0_16`, or use `inputs.zig-overlay.packages.${
          builtins.currentSystem or "x86_64-linux"
        }.master` for nightlies.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
  };
}
