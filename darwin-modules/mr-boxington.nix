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
in
{
  options.programs.mr-boxington = mbxLib.mkCommonOptions {
    inherit pkgs defaultPackage;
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
      systemPackages = [ cfg.package ];
      variables = lib.mkIf (envVars != { }) envVars;
      systemPath = lib.mkIf cfg.wrapCargo (lib.mkBefore [ "${cfg.package}/libexec/mbx" ]);
    };
  };
}
