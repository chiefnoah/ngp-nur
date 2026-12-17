{ lib }:
let
  # Map settings whose MBX_* environment variable name does not follow MBX_<SECTION>_<KEY>.
  envNameOverrides = {
    "linker.default" = "MBX_LINKER";
    "scheduler.enabled" = "MBX_SCHEDULER";
  };

  formatScalar = value: if builtins.isBool value then lib.boolToString value else toString value;

  formatEnvValue =
    value:
    if builtins.isList value then
      lib.concatMapStringsSep "," formatScalar value
    else
      formatScalar value;

  envKeyFor =
    path:
    let
      dotted = lib.concatStringsSep "." path;
    in
    envNameOverrides.${dotted} or ("MBX_" + lib.toUpper (lib.concatStringsSep "_" path));

  # Flatten one- or two-level TOML settings into MBX_* environment variables.
  # Deeper nested tables (such as linker.profiles) have no environment variable equivalent.
  collectEnvEntries =
    prefix: attrs:
    lib.concatLists (
      lib.mapAttrsToList (
        name: value:
        let
          path = prefix ++ [ name ];
        in
        if value == null then
          [ ]
        else if builtins.isAttrs value && !lib.isDerivation value then
          if prefix == [ ] then collectEnvEntries path value else [ ]
        else
          [
            (lib.nameValuePair (envKeyFor path) (formatEnvValue value))
          ]
      ) attrs
    );

  # Collect dotted keys that cannot be represented as MBX_* environment variables.
  unsupportedEnvKeys =
    settings:
    lib.concatLists (
      lib.mapAttrsToList (
        section: sectionVal:
        if builtins.isAttrs sectionVal && !lib.isDerivation sectionVal then
          lib.concatLists (
            lib.mapAttrsToList (
              key: val: lib.optional (builtins.isAttrs val && !lib.isDerivation val) "${section}.${key}"
            ) sectionVal
          )
        else
          [ ]
      ) settings
    );
in
{
  inherit unsupportedEnvKeys;

  settingsToEnv = settings: builtins.listToAttrs (collectEnvEntries [ ] settings);

  mkCommonOptions =
    {
      pkgs,
      defaultPackage,
    }:
    let
      tomlFormat = pkgs.formats.toml { };
    in
    {
      enable = lib.mkEnableOption "mr-boxington (mbx) shared Rust build cache";

      package = lib.mkOption {
        type = lib.types.package;
        default = defaultPackage;
        defaultText = "the mr-boxington package provided by ngp-nur";
        description = "mr-boxington package to install.";
      };

      wrapCargo = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Prepend the mbx Cargo shim directory to PATH so plain cargo commands run through mbx.";
      };

      settings = lib.mkOption {
        inherit (tomlFormat) type;
        default = { };
        example = {
          gc.max_total_size = "50GiB";
          scheduler.reserve_cpus = 2;
        };
        description = "mr-boxington configuration settings (see https://mr-boxington.jdx.dev/configuration).";
      };

      environment = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        example = {
          MBX_DISPLAY = "plain";
        };
        description = "Extra MBX_* environment variables exported alongside settings.";
      };
    };

  rustAnalyzerConfig = package: {
    check.overrideCommand = [
      "${package}/libexec/mbx/cargo"
      "check"
      "--workspace"
      "--all-targets"
      "--target-dir"
      "target/rust-analyzer"
      "--message-format=json"
    ];
  };
}
