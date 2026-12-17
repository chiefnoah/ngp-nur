{
  pkgs,
  ...
}:
let
  inherit (pkgs) lib;
  mbxLib = import ../lib/mr-boxington.nix { inherit lib; };
  nixosModule = import ../nixos-modules/mr-boxington.nix;
  homeModule = import ../home-modules/mr-boxington.nix;
  darwinModule = import ../darwin-modules/mr-boxington.nix;

  stubMbx = pkgs.runCommand "mr-boxington-stub" { } ''
    mkdir -p "$out/bin" "$out/libexec/mbx"
    cat > "$out/bin/mbx" <<'EOF'
    #!/bin/sh
    echo "mbx 0.0.0-stub"
    EOF
    cp "$out/bin/mbx" "$out/libexec/mbx/cargo"
    chmod +x "$out/bin/mbx" "$out/libexec/mbx/cargo"
  '';

  failedMessages =
    assertions: map (item: item.message) (lib.filter (item: !item.assertion) assertions);

  mkPlatformPkgs =
    isDarwin:
    pkgs
    // {
      stdenv = pkgs.stdenv // {
        hostPlatform = pkgs.stdenv.hostPlatform // {
          inherit isDarwin;
          isLinux = !isDarwin;
        };
      };
    };

  hmShim = {
    options = {
      assertions = lib.mkOption {
        type = lib.types.listOf (lib.types.attrsOf lib.types.anything);
        default = [ ];
      };
      home = {
        packages = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
        };
        sessionPath = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
        };
        sessionVariables = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          default = [ ];
        };
        file = lib.mkOption {
          type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
          default = { };
        };
      };
      xdg.configFile = lib.mkOption {
        type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
        default = { };
      };
    };
  };

  darwinShim = {
    options = {
      assertions = lib.mkOption {
        type = lib.types.listOf (lib.types.attrsOf lib.types.anything);
        default = [ ];
      };
      environment = {
        systemPackages = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
        };
        variables = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          default = { };
        };
        systemPath = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "/run/current-system/sw/bin"
            "/usr/bin"
          ];
        };
      };
    };
  };

  evalNixos =
    module:
    import (pkgs.path + "/nixos/lib/eval-config.nix") {
      inherit pkgs;
      system = pkgs.stdenv.hostPlatform.system;
      modules = [
        nixosModule
        {
          boot.isContainer = true;
          system.stateVersion = "26.05";
        }
        module
      ];
    };

  evalHome =
    {
      isDarwin ? false,
      module,
    }:
    lib.evalModules {
      specialArgs = {
        pkgs = mkPlatformPkgs isDarwin;
      };
      modules = [
        hmShim
        homeModule
        module
      ];
    };

  evalDarwin =
    module:
    lib.evalModules {
      specialArgs = {
        pkgs = mkPlatformPkgs true;
      };
      modules = [
        darwinShim
        darwinModule
        module
      ];
    };

  # 1. Verify settingsToEnv maps scalars, lists, booleans, and special keys.
  envConversion = mbxLib.settingsToEnv {
    cache_dir = "/var/cache/mbx";
    cc = true;
    build_servers = [
      "buildbox"
      "me@10.0.0.2"
    ];
    gc.max_total_size = "50GiB";
    scheduler = {
      enabled = false;
      reserve_cpus = 2;
    };
    linker.default = "rust-lld";
  };

  # 2. Verify unsupported nested tables are detected for host-level assertions.
  nestedUnsupported = mbxLib.unsupportedEnvKeys {
    linker.profiles.dev.default = "rust-lld";
  };

  # 3. NixOS full configuration with wrapCargo, build server, settings, and env override.
  nixosFull = evalNixos {
    programs.mr-boxington = {
      enable = true;
      package = stubMbx;
      enableBuildServer = true;
      settings = {
        cache_dir = "/var/cache/mbx";
        gc.max_total_size = "50GiB";
        scheduler.reserve_cpus = 2;
        display = "auto";
      };
      environment = {
        MBX_DISPLAY = "plain";
      };
    };
  };

  # 4. NixOS with wrapCargo disabled and nested table assertion failure.
  nixosNoWrap = evalNixos {
    programs.mr-boxington = {
      enable = true;
      package = stubMbx;
      wrapCargo = false;
    };
  };

  nixosNestedFail = evalNixos {
    programs.mr-boxington = {
      enable = true;
      package = stubMbx;
      settings.linker.profiles.dev.default = "rust-lld";
    };
  };

  # 5. Home Manager on Linux with TOML settings (including nested tables) and rust-analyzer.
  homeLinux = evalHome {
    isDarwin = false;
    module = {
      programs.mr-boxington = {
        enable = true;
        package = stubMbx;
        enableRustAnalyzer = true;
        settings = {
          gc.max_total_size = "50GiB";
          linker.profiles.dev.default = "rust-lld";
        };
        environment = {
          MBX_VERIFY = "1";
        };
      };
    };
  };

  # 6. Home Manager on Darwin writes both XDG and Application Support paths.
  homeDarwin = evalHome {
    isDarwin = true;
    module = {
      programs.mr-boxington = {
        enable = true;
        package = stubMbx;
        enableRustAnalyzer = true;
        settings.gc.max_total_size = "30GiB";
      };
    };
  };

  # 7. nix-darwin module prepends shim to systemPath and exports MBX_* variables.
  darwinFull = evalDarwin {
    programs.mr-boxington = {
      enable = true;
      package = stubMbx;
      settings = {
        gc.max_total_size = "40GiB";
        scheduler.enabled = true;
      };
      environment = {
        MBX_SAVINGS = "plain";
      };
    };
  };

  darwinNestedFail = evalDarwin {
    programs.mr-boxington = {
      enable = true;
      package = stubMbx;
      settings.linker.profiles.dev.default = "rust-lld";
    };
  };

  checks = [
    {
      name = "settingsToEnv converts scalars, lists, booleans, and special keys";
      ok =
        envConversion == {
          MBX_CACHE_DIR = "/var/cache/mbx";
          MBX_CC = "true";
          MBX_BUILD_SERVERS = "buildbox,me@10.0.0.2";
          MBX_GC_MAX_TOTAL_SIZE = "50GiB";
          MBX_SCHEDULER = "false";
          MBX_SCHEDULER_RESERVE_CPUS = "2";
          MBX_LINKER = "rust-lld";
        };
    }
    {
      name = "unsupportedEnvKeys detects linker.profiles";
      ok = nestedUnsupported == [ "linker.profiles" ];
    }
    {
      name = "NixOS module has no failed assertions and installs mbx + bubblewrap";
      ok =
        (failedMessages nixosFull.config.assertions) == [ ]
        && builtins.elem stubMbx nixosFull.config.environment.systemPackages
        && builtins.elem pkgs.bubblewrap nixosFull.config.environment.systemPackages;
    }
    {
      name = "NixOS module exports settings as sessionVariables with environment precedence";
      ok =
        nixosFull.config.environment.sessionVariables.MBX_CACHE_DIR == "/var/cache/mbx"
        && nixosFull.config.environment.sessionVariables.MBX_GC_MAX_TOTAL_SIZE == "50GiB"
        && nixosFull.config.environment.sessionVariables.MBX_SCHEDULER_RESERVE_CPUS == "2"
        && nixosFull.config.environment.sessionVariables.MBX_DISPLAY == "plain";
    }
    {
      name = "NixOS module prepends Cargo shim when wrapCargo is true and skips it when false";
      ok =
        let
          shimPath = builtins.unsafeDiscardStringContext "${stubMbx}/libexec/mbx";
        in
        lib.hasInfix shimPath nixosFull.config.environment.extraInit
        && !(lib.hasInfix shimPath nixosNoWrap.config.environment.extraInit);
    }
    {
      name = "NixOS module fails assertion on nested table settings";
      ok =
        let
          msgs = failedMessages nixosNestedFail.config.assertions;
        in
        builtins.length msgs == 1 && lib.hasInfix "linker.profiles" (builtins.head msgs);
    }
    {
      name = "Home Manager (Linux) installs package, prepends sessionPath, and writes XDG files";
      ok =
        builtins.elem stubMbx homeLinux.config.home.packages
        && builtins.head homeLinux.config.home.sessionPath == "${stubMbx}/libexec/mbx"
        && homeLinux.config.home.sessionVariables.MBX_VERIFY == "1"
        && homeLinux.config.xdg.configFile ? "mbx/config.toml"
        && homeLinux.config.xdg.configFile ? "rust-analyzer/rust-analyzer.toml"
        && !(homeLinux.config.home.file ? "Library/Application Support/mbx/config.toml");
    }
    {
      name = "Home Manager (Darwin) writes Application Support and XDG mbx config";
      ok =
        homeDarwin.config.xdg.configFile ? "mbx/config.toml"
        && homeDarwin.config.home.file ? "Library/Application Support/mbx/config.toml"
        && homeDarwin.config.home.file ? "Library/Application Support/rust-analyzer/rust-analyzer.toml"
        && !(homeDarwin.config.xdg.configFile ? "rust-analyzer/rust-analyzer.toml");
    }
    {
      name = "nix-darwin module prepends shim to systemPath and exports MBX_* variables";
      ok =
        (failedMessages darwinFull.config.assertions) == [ ]
        && builtins.elem stubMbx darwinFull.config.environment.systemPackages
        && builtins.head darwinFull.config.environment.systemPath == "${stubMbx}/libexec/mbx"
        && darwinFull.config.environment.variables.MBX_GC_MAX_TOTAL_SIZE == "40GiB"
        && darwinFull.config.environment.variables.MBX_SCHEDULER == "true"
        && darwinFull.config.environment.variables.MBX_SAVINGS == "plain";
    }
    {
      name = "nix-darwin module fails assertion on nested table settings";
      ok =
        let
          msgs = failedMessages darwinNestedFail.config.assertions;
        in
        builtins.length msgs == 1 && lib.hasInfix "linker.profiles" (builtins.head msgs);
    }
  ];

  failed = lib.filter (c: !c.ok) checks;
in
assert lib.assertMsg (failed == [ ])
  "mr-boxington module checks failed: ${lib.concatMapStringsSep ", " (c: c.name) failed}";
pkgs.runCommand "mr-boxington-module-tests" { } ''
  grep -F 'max_total_size = "50GiB"' "${homeLinux.config.xdg.configFile."mbx/config.toml".source}"
  grep -F 'default = "rust-lld"' "${homeLinux.config.xdg.configFile."mbx/config.toml".source}"
  grep -F '"${stubMbx}/libexec/mbx/cargo"' "${
    homeLinux.config.xdg.configFile."rust-analyzer/rust-analyzer.toml".source
  }"
  grep -F '"target/rust-analyzer"' "${
    homeLinux.config.xdg.configFile."rust-analyzer/rust-analyzer.toml".source
  }"
  touch "$out"
''
