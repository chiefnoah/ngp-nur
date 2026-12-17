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
  tomlFormat = pkgs.formats.toml { };
  configFile = tomlFormat.generate "mbx-config.toml" cfg.settings;
  raConfigFile = tomlFormat.generate "rust-analyzer.toml" (mbxLib.rustAnalyzerConfig cfg.package);
  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
in
{
  options.programs.mr-boxington =
    (mbxLib.mkCommonOptions {
      inherit pkgs defaultPackage;
    })
    // {
      enableRustAnalyzer = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Write check.overrideCommand to rust-analyzer.toml so editor checks run through mbx.";
      };
    };

  config = lib.mkIf cfg.enable {
    home = {
      packages = [ cfg.package ];

      sessionPath = lib.mkIf cfg.wrapCargo (lib.mkBefore [ "${cfg.package}/libexec/mbx" ]);

      sessionVariables = lib.mkIf (cfg.environment != { }) cfg.environment;

      # On macOS, mbx reads Application Support when XDG_CONFIG_HOME is unset,
      # and rust-analyzer always reads Application Support.
      file =
        lib.optionalAttrs (cfg.settings != { } && isDarwin) {
          "Library/Application Support/mbx/config.toml".source = configFile;
        }
        // lib.optionalAttrs (cfg.enableRustAnalyzer && isDarwin) {
          "Library/Application Support/rust-analyzer/rust-analyzer.toml".source = raConfigFile;
        };
    };

    xdg.configFile =
      lib.optionalAttrs (cfg.settings != { }) {
        "mbx/config.toml".source = configFile;
      }
      // lib.optionalAttrs (cfg.enableRustAnalyzer && !isDarwin) {
        "rust-analyzer/rust-analyzer.toml".source = raConfigFile;
      };
  };
}
