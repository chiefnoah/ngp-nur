{
  config,
  lib,
  pkgs,
  hookModule,
  ...
}:
let
  cfg = config.hooks.deslop-please;
  defaultPackage = pkgs.callPackage ../pkgs/deslop-please { };

  languagePatterns = {
    rust = [
      "\\.rs$"
      "(^|/)Cargo\\.toml$"
    ];
    typescript = [
      "\\.(m|c)?[jt]sx?$"
      "(^|/)(package|tsconfig|jsconfig)\\.json$"
      "(^|/)pnpm-workspace\\.yaml$"
    ];
    go = [
      "\\.go$"
      "(^|/)go\\.(mod|work)$"
    ];
    python = [
      "\\.py$"
      "(^|/)(pyproject\\.toml|setup\\.(py|cfg))$"
    ];
    swift = [
      "\\.swift$"
      "(^|/)Package\\.swift$"
    ];
    java = [
      "\\.java$"
      "(^|/)(pom\\.xml|(build|settings)\\.gradle(\\.kts)?)$"
    ];
    kotlin = [
      "\\.kts?$"
      "(^|/)(build|settings)\\.gradle(\\.kts)?$"
    ];
    cpp = [
      "\\.([ch]pp|[ch]xx|cc|hh|h)$"
      "(^|/)CMakeLists\\.txt$"
    ];
  };

  selectedLanguages =
    if cfg.settings.languages == [ ] then
      builtins.attrNames languagePatterns
    else
      cfg.settings.languages;

  allowPattern = lib.optional (
    cfg.settings.allow != null
  ) "^${lib.escapeRegex (lib.removePrefix "./" cfg.settings.allow)}$";

  filePatterns = lib.unique (
    lib.concatMap (lang: languagePatterns.${lang}) selectedLanguages ++ allowPattern
  );

  defaultFiles = "(${lib.concatStringsSep "|" filePatterns})";

  flagArgs =
    lib.optionals (cfg.settings.allow != null) [
      "--allow"
      cfg.settings.allow
    ]
    ++ lib.optionals (cfg.settings.ignore != [ ]) [
      "--ignore"
      (lib.concatStringsSep "," cfg.settings.ignore)
    ]
    ++ lib.optionals (cfg.settings.languages != [ ]) [
      "--lang"
      (lib.concatStringsSep "," cfg.settings.languages)
    ]
    ++ lib.optionals (cfg.settings.target != null) [
      "--target"
      cfg.settings.target
    ]
    ++ lib.optionals (cfg.settings.features != [ ]) [
      "--features"
      (lib.concatStringsSep "," cfg.settings.features)
    ]
    ++ lib.optional cfg.settings.allFeatures "--all-features"
    ++ lib.optional cfg.settings.noDefaultFeatures "--no-default-features"
    ++ lib.optional (cfg.settings.format == "json") "--json"
    ++ lib.optional (cfg.settings.format == "sarif") "--sarif";

  entryScript = pkgs.writeShellScript "precommit-deslop-please" ''
    set -euo pipefail
    exec ${lib.getExe cfg.package} ${lib.escapeShellArgs flagArgs} "$@"${
      lib.optionalString (cfg.settings.scope != null) " ${lib.escapeShellArg cfg.settings.scope}"
    }
  '';
in
{
  options.hooks.deslop-please = lib.mkOption {
    description = "deslop-please hook";
    type = lib.types.submodule {
      imports = [ hookModule ];
      options.settings = {
        scope = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "my-crate";
          description = "Optional crate, package, or module scope positional argument.";
        };
        allow = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = ".deslop-please.allow";
          description = "Allowlist file path passed to --allow.";
        };
        ignore = lib.mkOption {
          type = lib.types.listOf (
            lib.types.enum [
              "module-cycle"
              "tangle"
              "field-leak"
              "shallow-module"
              "wide-directory"
              "long-file"
              "time-in-test"
            ]
          );
          default = [ ];
          description = "Lint classes to ignore (--ignore).";
        };
        languages = lib.mkOption {
          type = lib.types.listOf (
            lib.types.enum [
              "rust"
              "typescript"
              "go"
              "python"
              "swift"
              "java"
              "kotlin"
              "cpp"
            ]
          );
          default = [ ];
          description = "Languages to read (--lang). Defaults to every language found when empty.";
        };
        target = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "x86_64-pc-windows-msvc";
          description = "Target triple for Rust cfg evaluation (--target).";
        };
        features = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Cargo features to activate (--features).";
        };
        allFeatures = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Activate all Cargo features (--all-features).";
        };
        noDefaultFeatures = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Do not activate the default Cargo feature (--no-default-features).";
        };
        format = lib.mkOption {
          type = lib.types.enum [
            "text"
            "json"
            "sarif"
          ];
          default = "text";
          description = "Diagnostic output format (text, json, or sarif).";
        };
      };
    };
    default = { };
  };

  config.hooks.deslop-please = lib.mapAttrs (_: lib.mkDefault) {
    name = "deslop-please";
    description = "Lint workspace architecture for deep modules and narrow interfaces";
    package = defaultPackage;
    entry = builtins.toString entryScript;
    files = defaultFiles;
    pass_filenames = false;
    require_serial = true;
  };
}
