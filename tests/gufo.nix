{
  pkgs,
  gufo,
  ...
}:
let
  inherit (pkgs) lib;
  gufoLib = import ../lib/gufo.nix { inherit lib; };
  nixosModule = import ../nixos-modules/gufo.nix { inherit gufo; };
  homeModule = import ../home-modules/gufo.nix { inherit gufo; };
  releasePkg = gufo.packages.x86_64-linux.release;

  evalNixos =
    module:
    import (pkgs.path + "/nixos/lib/eval-config.nix") {
      inherit pkgs;
      system = "x86_64-linux";
      modules = [
        nixosModule
        {
          boot.isContainer = true;
          system.stateVersion = "26.05";
        }
        module
      ];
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
        sessionVariables = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          default = { };
        };
      };
      xdg.dataHome = lib.mkOption {
        type = lib.types.str;
        default = "/home/alice/.local/share";
      };
      systemd.user.services = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        default = { };
      };
    };
  };

  evalHome =
    {
      system ? "x86_64-linux",
      module,
    }:
    lib.evalModules {
      specialArgs = {
        pkgs =
          if system == "x86_64-linux" then
            pkgs
          else
            pkgs
            // {
              stdenv = pkgs.stdenv // {
                hostPlatform = pkgs.stdenv.hostPlatform // {
                  inherit system;
                };
              };
            };
      };
      modules = [
        hmShim
        homeModule
        module
      ];
    };

  failedMessages =
    assertions: map (item: item.message) (lib.filter (item: !item.assertion) assertions);

  # Evaluate a realistic NixOS configuration with multiple instances, model sync, and host tuning.
  nixosFull = evalNixos {
    services.gufo = {
      hostTuning = {
        gttSizeMiB = 121539;
        npuKeepAwake = true;
      };
      instances = {
        llm = {
          model = "qwen3.8-flash-next";
          servedModelNames = [
            "flash-next"
            "qwen"
          ];
          port = 8080;
          openFirewall = true;
          sessions = 2;
          context = 131072;
          logLevel = "info";
          llm = {
            temperature = 0.7;
            topK = 40;
            reasoningEffort = "medium";
            reasoningBudget = 4096;
            speculative = "dflash2";
            dflashModel = "/var/lib/gufo/models/draft.gguf";
            cacheRamBytes = 17179869184;
            cacheRamReserveBytes = 8589934592;
            cacheDisk = "/var/cache/gufo/llm";
            cacheDiskBytes = 68719476736;
            stallTimeoutMs = 90000;
            logProgress = true;
          };
          environmentFiles = [ "/run/secrets/gufo-hf.env" ];
        };
        embed = {
          modality = "embedding";
          model = "/var/lib/gufo/models/embeddinggemma-2";
          port = 8081;
          embedding.defaultPromptName = "query";
          extraArgs = [ "--npu" ];
        };
        tts = {
          modality = "tts";
          model = "qwen3-tts";
          port = 8082;
          context = 4096;
          tts.voices = {
            plain = "/var/lib/gufo/voices/plain.wav";
            narrator = {
              wav = "/var/lib/gufo/voices/narrator.wav";
              text = "100% ready";
              language = "english";
            };
          };
        };
        image = {
          modality = "image";
          model = "/var/lib/gufo/models/qwen-image";
          port = 8083;
          image = {
            loras.style = "/var/lib/gufo/loras/style.safetensors";
            loraDefaults.style = 0.8;
          };
        };
        video = {
          modality = "video";
          model = "/var/lib/gufo/models/minimax-h3";
          port = 8084;
          sessions = 1;
          video = {
            root = "/var/lib/gufo/video-jobs";
            ttl = 7200;
          };
        };
        disabled = {
          enable = false;
          model = "unused";
          port = 8080;
        };
      };
    };

    services.gufo-model-sync = {
      enable = true;
      models = [ "qwen3-asr" ];
    };
  };

  nixosInvalid = evalNixos {
    services.gufo.instances = {
      a = {
        model = "m1";
        host = "0.0.0.0";
        port = 8080;
        llm.cacheDisk = "/var/cache/gufo/shared";
      };
      b = {
        model = "m2";
        host = "127.0.0.1";
        port = 8080;
        logLevel = "warn";
        llm = {
          cacheDisk = "/var/cache/gufo/shared/";
          logProgress = true;
          reasoningBudget = -2;
        };
      };
      badEmbed = {
        modality = "embedding";
        model = "e1";
        port = 8085;
        sessions = 2;
        context = 1024;
        llm.temperature = 0.5;
      };
      badImage = {
        modality = "image";
        model = "i1";
        port = 8086;
        image.loraDefaults.missing = 1.0;
      };
    };
  };

  hmFull = evalHome {
    module = {
      programs.gufo.enable = true;
      services.gufo.instances.llm = {
        model = "qwen3.8-flash-next";
        port = 8080;
        llm.cacheDisk = "/home/alice/.cache/gufo/llm";
        environmentFiles = [ "/home/alice/.config/gufo/env" ];
      };
    };
  };

  hmWrongPlatform = evalHome {
    system = "aarch64-darwin";
    module = {
      programs.gufo = {
        enable = true;
        package = pkgs.hello;
      };
    };
  };

  hmIdle = evalHome {
    system = "aarch64-darwin";
    module = { };
  };

  llmService = nixosFull.config.systemd.services.gufo-llm;
  ttsService = nixosFull.config.systemd.services.gufo-tts;
  embedService = nixosFull.config.systemd.services.gufo-embed;
  imageService = nixosFull.config.systemd.services.gufo-image;
  videoService = nixosFull.config.systemd.services.gufo-video;
  syncService = nixosFull.config.systemd.services.gufo-model-sync;
  invalidMsgs = failedMessages nixosInvalid.config.assertions;

  evalAssertions =
    assert lib.assertMsg (failedMessages nixosFull.config.assertions == [ ]) (
      "Unexpected NixOS assertion failures: "
      + lib.concatStringsSep "; " (failedMessages nixosFull.config.assertions)
    );
    assert lib.assertMsg
      (lib.hasPrefix "${releasePkg}/bin/gufo serve --host 127.0.0.1 --port 8080 --sessions 2 --log-level info llm --model qwen3.8-flash-next --served-model-name flash-next --served-model-name qwen --context 131072" llmService.serviceConfig.ExecStart)
      "Unexpected llm ExecStart: ${llmService.serviceConfig.ExecStart}";
    assert lib.assertMsg
      (lib.hasInfix "--cache-disk /var/cache/gufo/llm" llmService.serviceConfig.ExecStart)
      "Missing --cache-disk flag";
    assert lib.assertMsg (lib.hasInfix "--log-progress" llmService.serviceConfig.ExecStart)
      "Missing --log-progress flag";
    assert lib.assertMsg (
      llmService.serviceConfig.LimitMEMLOCK == "infinity"
    ) "LimitMEMLOCK must be infinity";
    assert lib.assertMsg (
      llmService.serviceConfig.Restart == "on-failure"
    ) "Restart must be on-failure";
    assert lib.assertMsg (
      llmService.serviceConfig.PrivateDevices == false
    ) "PrivateDevices must be false";
    assert lib.assertMsg (
      llmService.serviceConfig.DevicePolicy == "closed"
    ) "DevicePolicy must be closed";
    assert lib.assertMsg (
      llmService.serviceConfig.DeviceAllow == [
        "char-kfd rw"
        "char-drm rw"
        "char-accel rw"
      ]
    ) "DeviceAllow must use systemd char-* device group specifiers, not directory paths";
    assert lib.assertMsg (
      llmService.serviceConfig.EnvironmentFile == [ "/run/secrets/gufo-hf.env" ]
    ) "EnvironmentFile not wired";
    assert lib.assertMsg (lib.hasInfix "100%% ready" ttsService.serviceConfig.ExecStart)
      "Percent sign in ExecStart was not escaped for systemd";
    assert lib.assertMsg
      (lib.hasInfix "--default-prompt-name query --npu" embedService.serviceConfig.ExecStart)
      "Unexpected embedding ExecStart";
    assert lib.assertMsg
      (lib.hasInfix "--lora 'style=/var/lib/gufo/loras/style.safetensors' --lora-default style:0.800000" imageService.serviceConfig.ExecStart)
      "Unexpected image ExecStart: ${imageService.serviceConfig.ExecStart}";
    assert lib.assertMsg
      (lib.hasInfix "--root /var/lib/gufo/video-jobs --ttl 7200" videoService.serviceConfig.ExecStart)
      "Unexpected video ExecStart";
    assert lib.assertMsg (
      !(nixosFull.config.systemd.services ? gufo-disabled)
    ) "Disabled instance should not generate a systemd service";
    assert lib.assertMsg (
      nixosFull.config.networking.firewall.allowedTCPPorts == [ 8080 ]
    ) "Only openFirewall instances should open TCP ports";
    assert lib.assertMsg (
      builtins.elem "amdgpu.gttsize=121539" nixosFull.config.boot.kernelParams
      && builtins.elem "ttm.pages_limit=31113984" nixosFull.config.boot.kernelParams
    ) "Missing GTT kernel parameters";
    assert lib.assertMsg (lib.hasInfix ''SUBSYSTEM=="accel"'' nixosFull.config.services.udev.extraRules)
      "Missing NPU power udev rule";
    assert lib.assertMsg (
      syncService.environment.GUFO_MODELS_DIR == "/var/lib/gufo/models"
      && nixosFull.config.services.gufo-model-sync.package == releasePkg
    ) "gufo-model-sync should inherit release package and modelsDir";
    assert lib.assertMsg (
      lib.any (msg: lib.hasInfix "conflict on port 8080" msg) invalidMsgs
      && lib.any (msg: lib.hasInfix "llm.cacheDisk" msg) invalidMsgs
      && lib.any (msg: lib.hasInfix "logProgress" msg) invalidMsgs
      && lib.any (msg: lib.hasInfix "reasoningBudget" msg) invalidMsgs
      && lib.any (msg: lib.hasInfix "sessions is only valid" msg) invalidMsgs
      && lib.any (msg: lib.hasInfix "context is only valid" msg) invalidMsgs
      && lib.any (msg: lib.hasInfix "llm options are only valid" msg) invalidMsgs
      && lib.any (msg: lib.hasInfix "loraDefaults" msg) invalidMsgs
    ) ("Missing expected validation failures: " + lib.concatStringsSep "; " invalidMsgs);
    assert lib.assertMsg (
      failedMessages hmFull.config.assertions == [ ]
    ) "Home Manager full config failed assertions";
    assert lib.assertMsg (
      hmFull.config.home.packages == [ releasePkg ]
      && hmFull.config.home.sessionVariables.GUFO_MODELS_DIR == "/home/alice/.local/share/gufo/models"
      &&
        hmFull.config.home.sessionVariables.GUFO_EXTENSIONS_DIR
        == "/home/alice/.local/share/gufo/extensions"
      && hmFull.config.systemd.user.services.gufo-llm.Service.LimitMEMLOCK == "infinity"
      &&
        hmFull.config.systemd.user.services.gufo-llm.Service.EnvironmentFile
        == [ "/home/alice/.config/gufo/env" ]
    ) "Unexpected Home Manager outputs";
    assert lib.assertMsg (lib.any (msg: lib.hasInfix "x86_64-linux" msg) (
      failedMessages hmWrongPlatform.config.assertions
    )) "Home Manager should reject non-x86_64-linux when active";
    assert lib.assertMsg (
      failedMessages hmIdle.config.assertions == [ ]
      && hmIdle.config.home.packages == [ ]
      && hmIdle.config.systemd.user.services == { }
    ) "Inactive Home Manager module must stay silent on non-x86_64-linux";
    assert lib.assertMsg (
      gufoLib.buildServeArgs {
        host = "127.0.0.1";
        port = 8080;
        sessions = null;
        maxConnections = null;
        maxRequestBytes = null;
        logLevel = null;
        modality = "rerank";
        model = "qwen3-reranker";
        servedModelNames = [ ];
        context = null;
        mmproj = null;
        llm = { };
        tts = { };
        image = { };
        embedding = { };
        video = { };
        extraArgs = [ ];
      } == [
        "serve"
        "--host"
        "127.0.0.1"
        "--port"
        "8080"
        "rerank"
        "--model"
        "qwen3-reranker"
      ]
    ) "Unexpected rerank args";
    true;

  # Lightweight stub binary to verify real systemd startup, hardening, limits, and restarts in a VM.
  stubGufo = pkgs.writeShellScriptBin "gufo" ''
    set -euo pipefail
    mode="''${GUFO_STUB_MODE:-serve}"
    state_dir="''${GUFO_CACHE_TEST_DIR:-/var/cache/gufo/llm}"
    mkdir -p "$state_dir"
    printf '%s\n' "$*" > "$state_dir/args.txt"
    printf 'GUFO_MODELS_DIR=%s\nGUFO_EXTENSIONS_DIR=%s\nHF_TOKEN=%s\nMEMLOCK=%s\n' \
      "''${GUFO_MODELS_DIR:-}" \
      "''${GUFO_EXTENSIONS_DIR:-}" \
      "''${HF_TOKEN:-}" \
      "$(ulimit -l)" > "$state_dir/env.txt"

    # Trigger one simulated device_lost (exit 75) on first run to verify Restart=on-failure.
    marker="$state_dir/restarted.flag"
    if [ "$mode" = "fail-once" ] && [ ! -e "$marker" ]; then
      touch "$marker"
      exit 75
    fi

    exec ${lib.getExe pkgs.python3} -c '
    import http.server, sys
    port = int(sys.argv[1])
    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b"ok\n")
        def log_message(self, *args):
            pass
    http.server.HTTPServer(("127.0.0.1", port), Handler).serve_forever()
    ' "''${GUFO_STUB_PORT}"
  '';
in
assert evalAssertions;
pkgs.testers.runNixOSTest {
  name = "gufo";

  nodes.machine = {
    imports = [ nixosModule ];

    systemd.tmpfiles.rules = [
      "f /run/gufo-test.env 0640 root gufo - HF_TOKEN=test-secret"
    ];

    services.gufo = {
      package = stubGufo;
      hostTuning.npuKeepAwake = true;
      instances = {
        llm = {
          model = "qwen3.8-flash-next";
          servedModelNames = [ "qwen" ];
          port = 8080;
          llm.cacheDisk = "/var/cache/gufo/llm";
          environment = {
            GUFO_STUB_MODE = "fail-once";
            GUFO_STUB_PORT = "8080";
            GUFO_CACHE_TEST_DIR = "/var/cache/gufo/llm";
          };
          environmentFiles = [ "/run/gufo-test.env" ];
        };
        embed = {
          modality = "embedding";
          model = "embeddinggemma-2";
          port = 8081;
          environment = {
            GUFO_STUB_PORT = "8081";
            GUFO_CACHE_TEST_DIR = "/var/lib/gufo/models";
          };
        };
      };
    };

    system.stateVersion = "26.05";
  };

  testScript = ''
    machine.start()
    machine.wait_for_unit("gufo-llm.service")
    machine.wait_for_unit("gufo-embed.service")
    machine.wait_for_open_port(8080)
    machine.wait_for_open_port(8081)

    machine.succeed("curl --fail http://127.0.0.1:8080/ready")
    machine.succeed("curl --fail http://127.0.0.1:8081/ready")

    # Confirm Restart=on-failure recovered from the simulated exit 75 device_lost.
    machine.succeed("test -f /var/cache/gufo/llm/restarted.flag")

    # Confirm runtime args, environment variables, EnvironmentFile secret, and memlock limit.
    machine.succeed("grep -Fx 'serve --host 127.0.0.1 --port 8080 llm --model qwen3.8-flash-next --served-model-name qwen --cache-disk /var/cache/gufo/llm' /var/cache/gufo/llm/args.txt")
    machine.succeed("grep -Fx 'GUFO_MODELS_DIR=/var/lib/gufo/models' /var/cache/gufo/llm/env.txt")
    machine.succeed("grep -Fx 'GUFO_EXTENSIONS_DIR=/var/lib/gufo/extensions' /var/cache/gufo/llm/env.txt")
    machine.succeed("grep -Fx 'HF_TOKEN=test-secret' /var/cache/gufo/llm/env.txt")
    machine.succeed("grep -Fx 'MEMLOCK=unlimited' /var/cache/gufo/llm/env.txt")

    # Confirm tmpfiles created managed directories with expected ownership.
    machine.succeed("test -d /var/lib/gufo/models && test -d /var/lib/gufo/extensions && test -d /var/cache/gufo/llm")
    machine.succeed("test \"$(stat -c '%U:%G' /var/cache/gufo/llm)\" = 'gufo:gufo'")
  '';
}
