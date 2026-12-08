{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.opencode-v2;
  package = pkgs.callPackage ../pkgs/opencode-v2 { };
  arguments = [
    "serve"
    "--hostname"
    cfg.hostname
    "--port"
    (toString cfg.port)
  ]
  ++ lib.concatMap (origin: [
    "--cors"
    origin
  ]) cfg.cors;
  command = "${lib.getExe cfg.package} ${lib.escapeShellArgs arguments}";

  serviceEnv =
    cfg.environment
    // lib.optionalAttrs (cfg.password != null) {
      OPENCODE_SERVER_PASSWORD = cfg.password;
    }
    // lib.optionalAttrs (cfg.configFile != null) {
      OPENCODE_CONFIG = toString cfg.configFile;
    };

  servicePath = lib.concatStringsSep ":" (
    lib.optionals (cfg.extraPackages != [ ]) [ (lib.makeBinPath cfg.extraPackages) ]
    ++ [
      "${config.home.profileDirectory}/bin"
      "${config.home.homeDirectory}/.local/bin"
      "/nix/var/nix/profiles/default/bin"
    ]
    ++ lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
      "/opt/homebrew/bin"
      "/usr/local/bin"
      "/usr/bin"
      "/bin"
      "/usr/sbin"
      "/sbin"
    ]
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      "/run/current-system/sw/bin"
      "/usr/bin"
      "/bin"
    ]
  );

  # Load runtime secrets and PATH outside the Nix store.
  startScript = pkgs.writeShellScript "opencode-v2-start" ''
    set -euo pipefail
    umask 0077
    export PATH=${lib.escapeShellArg servicePath}''${PATH:+:$PATH}
    ${lib.optionalString (cfg.environmentFiles != [ ]) ''
      load_env_file() {
        local file="$1"
        local line key value
        if [ ! -r "$file" ]; then
          echo "OpenCode environment file is not readable: $file" >&2
          exit 1
        fi
        while IFS= read -r line || [ -n "$line" ]; do
          line="''${line%$'\r'}"
          line="''${line#"''${line%%[![:space:]]*}"}"
          case "$line" in
            ""|\#*) continue ;;
          esac
          case "$line" in
            *=*)
              key="''${line%%=*}"
              key="''${key#export }"
              value="''${line#*=}"
              if [[ ! "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
                echo "Invalid environment key in $file: $key" >&2
                exit 1
              fi
              if [ "''${#value}" -ge 2 ]; then
                case "$value" in
                  \"*\")
                    value="''${value#\"}"
                    value="''${value%\"}"
                    ;;
                  \'*\')
                    value="''${value#\'}"
                    value="''${value%\'}"
                    ;;
                esac
              fi
              export "$key=$value"
              ;;
          esac
        done < "$file"
      }
      ${lib.concatMapStringsSep "\n" (
        file: "load_env_file ${lib.escapeShellArg file}"
      ) cfg.environmentFiles}
    ''}
    ${lib.optionalString (cfg.passwordFile != null) ''
      if [ ! -r ${lib.escapeShellArg cfg.passwordFile} ]; then
        echo "OpenCode password file is not readable: "${lib.escapeShellArg cfg.passwordFile} >&2
        exit 1
      fi
      password=$(${lib.getExe' pkgs.coreutils "cat"} ${lib.escapeShellArg cfg.passwordFile})
      if [ -z "$password" ]; then
        echo 'OpenCode password file is empty' >&2
        exit 1
      fi
      export OPENCODE_SERVER_PASSWORD="$password"
    ''}
    exec ${command}
  '';
in
{
  options.services.opencode-v2 = {
    enable = lib.mkEnableOption "OpenCode V2 API and web server";

    package = lib.mkOption {
      type = lib.types.package;
      default = package;
      defaultText = "the opencode-v2 package provided by ngp-nur";
      description = "OpenCode V2 package to run.";
    };

    workingDirectory = lib.mkOption {
      type = lib.types.str;
      default = config.home.homeDirectory;
      defaultText = lib.literalExpression "config.home.homeDirectory";
      description = "Existing directory from which OpenCode serves projects.";
    };

    configFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "OpenCode configuration file for the service.";
    };

    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = "Packages added to the OpenCode service PATH.";
    };

    hostname = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Address on which OpenCode listens.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 4096;
      description = "TCP port on which OpenCode listens.";
    };

    password = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Server password. This value enters the Nix store. Use passwordFile for secrets.";
    };

    passwordFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/Users/noah/.config/opencode/server-password";
      description = "Runtime file that holds the server password.";
    };

    cors = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "https://app.example.com" ];
      description = "Additional allowed CORS origins. Each origin produces one --cors flag.";
    };

    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = "Extra environment variables for the OpenCode service.";
    };

    environmentFiles = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Runtime files of KEY=VALUE lines exported before OpenCode starts.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.password == null || cfg.passwordFile == null;
        message = "services.opencode-v2.password and passwordFile cannot both be set";
      }
      {
        assertion = cfg.password == null || cfg.password != "";
        message = "services.opencode-v2.password cannot be empty";
      }
    ];

    launchd.agents.opencode-v2 = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
      enable = true;
      config = {
        ProgramArguments = [ "${startScript}" ];
        WorkingDirectory = cfg.workingDirectory;
        KeepAlive = true;
        RunAtLoad = true;
        ProcessType = "Standard";
        StandardOutPath = "${config.home.homeDirectory}/Library/Logs/opencode-v2.log";
        StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/opencode-v2.log";
      }
      // lib.optionalAttrs (serviceEnv != { }) {
        EnvironmentVariables = serviceEnv;
      };
    };

    systemd.user.services.opencode-v2 = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      Unit = {
        Description = "OpenCode V2 API and web server";
        Documentation = [ "https://opencode.ai/v2/docs/cli/web/" ];
        After = [ "network-online.target" ];
        Wants = [ "network-online.target" ];
      };
      Service = {
        ExecStart = "${startScript}";
        WorkingDirectory = cfg.workingDirectory;
        Restart = "on-failure";
        UMask = "0077";
      }
      // lib.optionalAttrs (serviceEnv != { }) {
        Environment = lib.mapAttrsToList (
          name: value: ''"${name}=${lib.escape [ "\\" "\"" ] value}"''
        ) serviceEnv;
      };
      Install = {
        WantedBy = [ "default.target" ];
      };
    };
  };
}
