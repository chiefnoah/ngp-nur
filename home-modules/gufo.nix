{
  gufo ? null,
}:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  progCfg = config.programs.gufo;
  svcCfg = config.services.gufo;
  gufoLib = import ../lib/gufo.nix { inherit lib; };

  system = pkgs.stdenv.hostPlatform.system;

  defaultPackage =
    if gufo != null && builtins.hasAttr system gufo.packages then
      gufo.packages.${system}.release
    else
      null;

  enabledInstances = lib.filterAttrs (_: inst: inst.enable) svcCfg.instances;
  hasInstances = enabledInstances != { };
  isActive = progCfg.enable || hasInstances;

  mkUserService =
    name: inst:
    let
      dirs = gufoLib.writableDirs {
        inherit (svcCfg) modelsDir extensionsDir;
        instance = inst;
      };
      serviceEnv = {
        GUFO_MODELS_DIR = svcCfg.modelsDir;
        GUFO_EXTENSIONS_DIR = svcCfg.extensionsDir;
      }
      // inst.environment;
    in
    {
      Unit = {
        Description = "Gufo inference server (${name})";
        Documentation = [ "https://github.com/gufo-org/gufo" ];
        After = [ "network-online.target" ];
        Wants = [ "network-online.target" ];
      };
      Service = {
        ExecStartPre = gufoLib.systemdCmd (lib.getExe' pkgs.coreutils "mkdir") ([ "-p" ] ++ dirs);
        ExecStart = gufoLib.systemdCmd (lib.getExe inst.package) (gufoLib.buildServeArgs inst);
        # Unlimited memlock requires host PAM/systemd limits to permit it.
        LimitMEMLOCK = "infinity";
        Restart = "on-failure";
        RestartSec = "5s";
        UMask = "0077";
        Environment = lib.mapAttrsToList (
          key: value: ''"${key}=${lib.escape [ "\\" "\"" ] value}"''
        ) serviceEnv;
      }
      // lib.optionalAttrs (inst.environmentFiles != [ ]) {
        EnvironmentFile = inst.environmentFiles;
      };
      Install = {
        WantedBy = [ "default.target" ];
      };
    };
in
{
  options.programs.gufo = {
    enable = lib.mkEnableOption "Gufo CLI and environment";

    package = lib.mkOption (
      {
        type = lib.types.package;
        defaultText = lib.literalExpression "inputs.gufo.packages.\${pkgs.stdenv.hostPlatform.system}.release";
        description = "Gufo package installed by programs.gufo.";
      }
      // lib.optionalAttrs (defaultPackage != null) {
        default = defaultPackage;
      }
    );

    modelsDir = lib.mkOption {
      type = lib.types.str;
      default = "${config.xdg.dataHome}/gufo/models";
      defaultText = lib.literalExpression ''"''${config.xdg.dataHome}/gufo/models"'';
      description = "Directory exported as GUFO_MODELS_DIR.";
    };

    extensionsDir = lib.mkOption {
      type = lib.types.str;
      default = "${config.xdg.dataHome}/gufo/extensions";
      defaultText = lib.literalExpression ''"''${config.xdg.dataHome}/gufo/extensions"'';
      description = "Directory exported as GUFO_EXTENSIONS_DIR.";
    };
  };

  options.services.gufo = {
    package = lib.mkOption {
      type = lib.types.package;
      default = progCfg.package;
      defaultText = lib.literalExpression "config.programs.gufo.package";
      description = "Default Gufo package used by user service instances.";
    };

    modelsDir = lib.mkOption {
      type = lib.types.str;
      default = progCfg.modelsDir;
      defaultText = lib.literalExpression "config.programs.gufo.modelsDir";
      description = "Directory exported as GUFO_MODELS_DIR to user service instances.";
    };

    extensionsDir = lib.mkOption {
      type = lib.types.str;
      default = progCfg.extensionsDir;
      defaultText = lib.literalExpression "config.programs.gufo.extensionsDir";
      description = "Directory exported as GUFO_EXTENSIONS_DIR to user service instances.";
    };

    instances = lib.mkOption {
      type = lib.types.attrsOf (
        gufoLib.mkInstanceType {
          defaultPackage = svcCfg.package;
          defaultPackageText = lib.literalExpression "config.services.gufo.package";
          includeOpenFirewall = false;
        }
      );
      default = { };
      description = "Named Gufo user server instances. Each instance runs one systemd user service.";
    };
  };

  config = lib.mkMerge [
    {
      assertions =
        lib.optional isActive {
          assertion = system == "x86_64-linux";
          message = "gufo only supports x86_64-linux (AMD Strix Halo)";
        }
        ++ gufoLib.validateInstances enabledInstances;
    }

    (lib.mkIf progCfg.enable {
      home.packages = [ progCfg.package ];
      home.sessionVariables = {
        GUFO_MODELS_DIR = progCfg.modelsDir;
        GUFO_EXTENSIONS_DIR = progCfg.extensionsDir;
      };
    })

    (lib.mkIf hasInstances {
      systemd.user.services = lib.mapAttrs' (
        name: inst: lib.nameValuePair "gufo-${name}" (mkUserService name inst)
      ) enabledInstances;
    })
  ];
}
