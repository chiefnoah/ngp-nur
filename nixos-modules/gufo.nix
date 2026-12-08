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
  cfg = config.services.gufo;
  gufoLib = import ../lib/gufo.nix { inherit lib; };

  system = pkgs.stdenv.hostPlatform.system;
  pagesPerMiB = 256;

  defaultPackage =
    if gufo != null && builtins.hasAttr system gufo.packages then
      gufo.packages.${system}.release
    else
      null;

  enabledInstances = lib.filterAttrs (_: inst: inst.enable) cfg.instances;
  hasInstances = enabledInstances != { };
  hasHostTuning = cfg.hostTuning.gttSizeMiB != null || cfg.hostTuning.npuKeepAwake;
  hasModelSync = gufo != null && config.services.gufo-model-sync.enable;
  isActive = hasInstances || hasHostTuning || hasModelSync;

  managedDirs = lib.unique (
    [
      cfg.modelsDir
      cfg.extensionsDir
    ]
    ++ lib.concatMap (
      inst:
      lib.optional (inst.llm.cacheDisk != null) inst.llm.cacheDisk
      ++ lib.optional (inst.video.root != null) inst.video.root
    ) (lib.attrValues enabledInstances)
  );

  mkService =
    name: inst:
    let
      rwPaths = gufoLib.writableDirs {
        inherit (cfg) modelsDir extensionsDir;
        instance = inst;
      };
      userHome = config.users.users.${cfg.user}.home;
    in
    {
      description = "Gufo inference server (${name})";
      documentation = [ "https://github.com/gufo-org/gufo" ];
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      environment = {
        GUFO_MODELS_DIR = cfg.modelsDir;
        GUFO_EXTENSIONS_DIR = cfg.extensionsDir;
        HOME = userHome;
      }
      // inst.environment;
      serviceConfig = {
        ExecStart = gufoLib.systemdCmd (lib.getExe inst.package) (gufoLib.buildServeArgs inst);
        User = cfg.user;
        Group = cfg.group;
        SupplementaryGroups = [
          "render"
          "video"
        ];
        StateDirectory = "gufo";
        StateDirectoryMode = "0750";
        CacheDirectory = "gufo";
        CacheDirectoryMode = "0750";
        ReadWritePaths = rwPaths;
        # Unlimited memlock prevents GPU stalls during kernel memory compaction.
        LimitMEMLOCK = "infinity";
        # Gufo exits with status 75 on GPU device loss and expects supervisor restart.
        Restart = "on-failure";
        RestartSec = "5s";
        UMask = "0027";
        CapabilityBoundingSet = "";
        LockPersonality = true;
        NoNewPrivileges = true;
        # Expose only the AMD GPU and XDNA NPU device nodes.
        PrivateDevices = false;
        DevicePolicy = "closed";
        DeviceAllow = [
          "/dev/kfd rw"
          "/dev/dri rw"
          "/dev/accel rw"
        ];
        PrivateTmp = true;
        ProtectClock = true;
        ProtectControlGroups = true;
        ProtectHome = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectSystem = "strict";
        RestrictNamespaces = true;
        RestrictRealtime = true;
        SystemCallArchitectures = "native";
      }
      // lib.optionalAttrs (inst.environmentFiles != [ ]) {
        EnvironmentFile = inst.environmentFiles;
      };
    };
in
{
  imports = lib.optional (gufo != null) gufo.nixosModules.model-sync;

  options.services.gufo = {
    package = lib.mkOption (
      {
        type = lib.types.package;
        defaultText = lib.literalExpression "inputs.gufo.packages.\${pkgs.stdenv.hostPlatform.system}.release";
        description = "Default Gufo package used by instances and model synchronization.";
      }
      // lib.optionalAttrs (defaultPackage != null) {
        default = defaultPackage;
      }
    );

    user = lib.mkOption {
      type = lib.types.str;
      default = "gufo";
      description = "User account that runs Gufo instances. Create custom accounts separately.";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "gufo";
      description = "Group that runs Gufo instances. Create custom groups separately.";
    };

    modelsDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/gufo/models";
      description = "Directory exported as GUFO_MODELS_DIR and shared with gufo-model-sync.";
    };

    extensionsDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/gufo/extensions";
      description = "Directory exported as GUFO_EXTENSIONS_DIR for Gufo extension modules.";
    };

    hostTuning = {
      gttSizeMiB = lib.mkOption {
        type = lib.types.nullOr lib.types.ints.positive;
        default = null;
        example = 121539;
        description = "GPU GTT pool size in MiB (typically MemTotal MiB minus 4096). Sets amdgpu.gttsize and ttm.pages_limit.";
      };

      npuKeepAwake = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Disable runtime suspend on the AMD XDNA NPU via udev to avoid cold-wake latency.";
      };
    };

    instances = lib.mkOption {
      type = lib.types.attrsOf (
        gufoLib.mkInstanceType {
          defaultPackage = cfg.package;
          defaultPackageText = lib.literalExpression "config.services.gufo.package";
          includeOpenFirewall = true;
        }
      );
      default = { };
      description = "Named Gufo inference server instances. Each instance runs one systemd service.";
    };
  };

  config = lib.mkMerge [
    {
      assertions =
        lib.optional isActive {
          assertion = system == "x86_64-linux";
          message = "services.gufo only supports x86_64-linux (AMD Strix Halo)";
        }
        ++ gufoLib.validateInstances enabledInstances;
    }

    (lib.mkIf hasModelSync {
      services.gufo-model-sync = {
        package = lib.mkDefault cfg.package;
        directory = lib.mkDefault cfg.modelsDir;
        user = lib.mkDefault cfg.user;
        group = lib.mkDefault cfg.group;
      };
    })

    (lib.mkIf hasInstances {
      systemd.services = lib.mapAttrs' (
        name: inst: lib.nameValuePair "gufo-${name}" (mkService name inst)
      ) enabledInstances;

      systemd.tmpfiles.rules = map (
        dir: ''d "${lib.escape [ "\\" "\"" ] dir}" 0750 ${cfg.user} ${cfg.group} -''
      ) managedDirs;

      users.users.gufo = lib.mkIf (cfg.user == "gufo") {
        isSystemUser = true;
        inherit (cfg) group;
        home = "/var/lib/gufo";
        extraGroups = [
          "render"
          "video"
        ];
        description = "Gufo inference service user";
      };
      users.groups.gufo = lib.mkIf (cfg.group == "gufo") { };

      networking.firewall.allowedTCPPorts = lib.unique (
        map (inst: inst.port) (lib.filter (inst: inst.openFirewall) (lib.attrValues enabledInstances))
      );
    })

    (lib.mkIf (cfg.hostTuning.gttSizeMiB != null) {
      boot.kernelParams = [
        "amdgpu.gttsize=${toString cfg.hostTuning.gttSizeMiB}"
        "ttm.pages_limit=${toString (cfg.hostTuning.gttSizeMiB * pagesPerMiB)}"
      ];
    })

    (lib.mkIf cfg.hostTuning.npuKeepAwake {
      services.udev.extraRules = ''
        ACTION=="add|bind|change", SUBSYSTEM=="accel", KERNEL=="accel*", TEST=="device/power/control", ATTR{device/power/control}="on"
      '';
    })
  ];
}
