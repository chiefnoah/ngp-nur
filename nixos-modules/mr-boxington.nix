{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.mr-boxington;
  mbxLib = import ../lib/mr-boxington.nix { inherit lib; };
  defaultPackage = pkgs.callPackage ../pkgs/mr-boxington { };
  unsupportedKeys = mbxLib.unsupportedEnvKeys cfg.settings;
  envVars = (mbxLib.settingsToEnv cfg.settings) // cfg.environment;
  shimDir = "${cfg.package}/libexec/mbx";
in
{
  options.programs.mr-boxington =
    (mbxLib.mkCommonOptions {
      inherit pkgs defaultPackage;
    })
    // {
      enableBuildServer = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Install bubblewrap so other Linux hosts can offload dependency compiles to this host via SSH.";
      };
    };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = unsupportedKeys == [ ];
        message = ''
          programs.mr-boxington.settings contains nested tables without MBX_* environment variable equivalents: ${lib.concatStringsSep ", " unsupportedKeys}. Configure these through the Home Manager module instead.
        '';
      }
    ];

    environment = {
      systemPackages = [
        cfg.package
      ]
      ++ lib.optional cfg.enableBuildServer pkgs.bubblewrap;

      sessionVariables = lib.mkIf (envVars != { }) envVars;

      # Prepend the Cargo shim in /etc/set-environment so plain cargo commands use mbx.
      extraInit = lib.mkIf cfg.wrapCargo ''
        case "$PATH" in
          "${shimDir}":*|"${shimDir}") ;;
          *) export PATH="${shimDir}:$PATH" ;;
        esac
      '';
    };
  };
}
