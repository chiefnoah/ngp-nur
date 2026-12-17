{
  config,
  lib,
  pkgs,
  hookModule,
  ...
}:
let
  cfg = config.hooks.noalloc;
  defaultPackage = pkgs.callPackage ../pkgs/noalloc { };
  defaultGoPackage = if (config.tools.go or null) != null then config.tools.go else pkgs.go;

  flagArgs =
    lib.optionals (cfg.settings.dir != null) [
      "-C"
      cfg.settings.dir
    ]
    ++ lib.concatMap (v: [
      "-scratch"
      v
    ]) cfg.settings.scratch
    ++ lib.concatMap (v: [
      "-allow"
      v
    ]) cfg.settings.allow
    ++ lib.concatMap (v: [
      "-source"
      v
    ]) cfg.settings.source
    ++ lib.concatMap (v: [
      "-equivalents"
      v
    ]) cfg.settings.equivalents
    ++ lib.optional cfg.settings.requireEquivalents "-require-equivalents"
    ++ lib.optionals (cfg.settings.baseline != null) [
      "-baseline"
      cfg.settings.baseline
    ]
    ++ lib.optionals (cfg.settings.exemptions != null) [
      "-exemptions"
      cfg.settings.exemptions
    ]
    ++ lib.optionals (cfg.settings.kinds != [ ]) [
      "-kinds"
      (lib.concatStringsSep "," cfg.settings.kinds)
    ]
    ++ lib.optionals (cfg.settings.lineOnly != [ ]) [
      "-line-only"
      (lib.concatStringsSep "," cfg.settings.lineOnly)
    ];

  # Keep configured flags before hook.args and package patterns last because
  # Go's flag package stops parsing flags at the first positional argument.
  entryScript = pkgs.writeShellScript "precommit-noalloc" ''
    set -euo pipefail
    export PATH="${lib.makeBinPath [ cfg.settings.goPackage ]}:$PATH"
    exec ${lib.getExe cfg.package} ${lib.escapeShellArgs flagArgs} "$@" ${lib.escapeShellArgs cfg.settings.packages}
  '';
in
{
  options.hooks.noalloc = lib.mkOption {
    description = "noalloc hook";
    type = lib.types.submodule {
      imports = [ hookModule ];
      options.settings = {
        goPackage = lib.mkOption {
          type = lib.types.package;
          default = defaultGoPackage;
          defaultText = lib.literalExpression "config.tools.go or pkgs.go";
          description = "Go toolchain package that noalloc invokes.";
        };
        dir = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Directory to run in (-C). Relative paths resolve from this directory.";
        };
        packages = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ "./..." ];
          description = "Go package patterns to check. Defaults to ./... when empty.";
        };
        baseline = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "noalloc.baseline";
          description = "Baseline file path passed to -baseline.";
        };
        exemptions = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "noalloc.exemptions";
          description = "Exemptions file path passed to -exemptions.";
        };
        kinds = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Allowed prefixes for //noalloc:exempt reasons (-kinds).";
        };
        lineOnly = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Exemption kinds that apply only to their own line (-line-only).";
        };
        scratch = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Types whose slice and map fields are reused memory (-scratch).";
        };
        allow = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Allowlist files passed to -allow.";
        };
        source = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Import path prefixes checked from source (-source).";
        };
        equivalents = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Equivalents files passed to -equivalents.";
        };
        requireEquivalents = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Fail lines and exemptions that call functions with zero-allocation replacements (-require-equivalents).";
        };
      };
    };
    default = { };
  };

  config.hooks.noalloc = lib.mapAttrs (_: lib.mkDefault) {
    name = "noalloc";
    description = "Check Go functions marked //noalloc:root for heap allocations";
    package = defaultPackage;
    extraPackages = [ cfg.settings.goPackage ];
    entry = builtins.toString entryScript;
    files = "\\.go$";
    pass_filenames = false;
    require_serial = true;
  };
}
