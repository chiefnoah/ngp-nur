{ lib }:
let
  modalities = [
    "llm"
    "embedding"
    "asr"
    "tts"
    "image"
    "video"
    "decision"
    "rerank"
  ];

  sessionModalities = [
    "llm"
    "video"
  ];

  contextModalities = [
    "llm"
    "tts"
    "asr"
    "decision"
  ];

  logLevels = [
    "error"
    "warn"
    "info"
    "debug"
  ];

  thinkModes = [
    "on"
    "off"
    "auto"
  ];

  reasoningEfforts = [
    "auto"
    "minimal"
    "low"
    "medium"
    "high"
    "xhigh"
    "max"
  ];

  speculativeModes = [
    "off"
    "dflash2"
    "dspark"
    "mtp"
  ];

  wildcardHosts = [
    "0.0.0.0"
    "::"
  ];

  minStallTimeoutMs = 60000;
  instanceNamePattern = "^[A-Za-z0-9_.@-]+$";

  optArg =
    flag: value:
    lib.optionals (value != null) [
      flag
      (toString value)
    ];

  hasAnyLlm =
    llm:
    llm.enableYarn
    || llm.logProgress
    || lib.any (value: value != null) [
      llm.maxTokens
      llm.temperature
      llm.topP
      llm.topK
      llm.minP
      llm.minKeep
      llm.seed
      llm.repeatPenalty
      llm.repeatLastN
      llm.frequencyPenalty
      llm.presencePenalty
      llm.think
      llm.reasoningEffort
      llm.preserveThinking
      llm.reasoningBudget
      llm.speculative
      llm.dflashModel
      llm.dsparkModel
      llm.mtpModel
      llm.maxPending
      llm.maxPendingPerClient
      llm.requestTimeoutMs
      llm.stallTimeoutMs
      llm.maxOutputBytes
      llm.maxBufferedOutputBytes
      llm.maxBufferedOutputTotal
      llm.cacheRamBytes
      llm.cacheRamReserveBytes
      llm.cacheDisk
      llm.cacheDiskBytes
      llm.cacheDiskStagingBytes
      llm.trace
    ];

  hasAnyVideo = video: video.root != null || video.manifest != null || video.ttl != null;

  voiceType = lib.types.coercedTo lib.types.str (wav: { inherit wav; }) (
    lib.types.submodule {
      options = {
        wav = lib.mkOption {
          type = lib.types.str;
          description = "Path to the reference WAV file for this voice.";
        };

        text = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Transcript text or path to a transcript file.";
        };

        language = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Default language for requests that omit language.";
        };
      };
    }
  );

  # Build the submodule type for one `services.gufo.instances.<name>` entry.
  mkInstanceType =
    {
      defaultPackage,
      defaultPackageText,
      includeOpenFirewall ? false,
    }:
    lib.types.submodule (
      { name, ... }:
      {
        options = {
          enable = lib.mkEnableOption "the ${name} Gufo server instance" // {
            default = true;
          };

          package = lib.mkOption {
            type = lib.types.package;
            default = defaultPackage;
            defaultText = defaultPackageText;
            description = "Gufo package for this instance.";
          };

          modality = lib.mkOption {
            type = lib.types.enum modalities;
            default = "llm";
            description = "Model modality that `gufo serve` exposes.";
          };

          model = lib.mkOption {
            type = lib.types.str;
            example = "qwen3.8-flash-next";
            description = "Installed model ID, GGUF file path, or model directory.";
          };

          servedModelNames = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            example = [ "qwen" ];
            description = "Public model IDs accepted by API clients. Repeat for aliases.";
          };

          host = lib.mkOption {
            type = lib.types.str;
            default = "127.0.0.1";
            description = "Listen address. Gufo has no authentication; bind localhost unless behind a proxy.";
          };

          port = lib.mkOption {
            type = lib.types.port;
            default = 8080;
            description = "TCP port on which this instance listens.";
          };

          logLevel = lib.mkOption {
            type = lib.types.nullOr (lib.types.enum logLevels);
            default = null;
            description = "Server log verbosity.";
          };

          maxConnections = lib.mkOption {
            type = lib.types.nullOr lib.types.ints.positive;
            default = null;
            description = "Maximum simultaneous HTTP connections.";
          };

          maxRequestBytes = lib.mkOption {
            type = lib.types.nullOr lib.types.ints.positive;
            default = null;
            description = "Maximum HTTP request body size in bytes.";
          };

          sessions = lib.mkOption {
            type = lib.types.nullOr lib.types.ints.positive;
            default = null;
            description = "Concurrent GPU request sessions (llm and video only).";
          };

          context = lib.mkOption {
            type = lib.types.nullOr lib.types.ints.positive;
            default = null;
            description = "Context token capacity (llm, tts, asr, and decision only).";
          };

          mmproj = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Vision or audio projector sidecar path (llm, tts, asr, and decision only).";
          };

          llm = {
            enableYarn = lib.mkEnableOption "YaRN context extension above 262144 tokens";

            maxTokens = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.positive;
              default = null;
              description = "Default maximum generated tokens per request.";
            };

            temperature = lib.mkOption {
              type = lib.types.nullOr lib.types.number;
              default = null;
              description = "Default sampling temperature.";
            };

            topP = lib.mkOption {
              type = lib.types.nullOr lib.types.number;
              default = null;
              description = "Default nucleus sampling probability mass.";
            };

            topK = lib.mkOption {
              type = lib.types.nullOr lib.types.int;
              default = null;
              description = "Default top-k token filter.";
            };

            minP = lib.mkOption {
              type = lib.types.nullOr lib.types.number;
              default = null;
              description = "Default min-p token filter.";
            };

            minKeep = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.unsigned;
              default = null;
              description = "Minimum tokens kept after sampling filters.";
            };

            seed = lib.mkOption {
              type = lib.types.nullOr lib.types.int;
              default = null;
              description = "Default random seed for sampling.";
            };

            repeatPenalty = lib.mkOption {
              type = lib.types.nullOr lib.types.number;
              default = null;
              description = "Default repetition penalty.";
            };

            repeatLastN = lib.mkOption {
              type = lib.types.nullOr lib.types.int;
              default = null;
              description = "Token window for repetition penalty.";
            };

            frequencyPenalty = lib.mkOption {
              type = lib.types.nullOr lib.types.number;
              default = null;
              description = "Default frequency penalty.";
            };

            presencePenalty = lib.mkOption {
              type = lib.types.nullOr lib.types.number;
              default = null;
              description = "Default presence penalty.";
            };

            think = lib.mkOption {
              type = lib.types.nullOr (lib.types.enum thinkModes);
              default = null;
              description = "Default reasoning mode.";
            };

            reasoningEffort = lib.mkOption {
              type = lib.types.nullOr (lib.types.enum reasoningEfforts);
              default = null;
              description = "Default reasoning effort level.";
            };

            preserveThinking = lib.mkOption {
              type = lib.types.nullOr (lib.types.enum thinkModes);
              default = null;
              description = "Keep earlier reasoning turns in conversation context.";
            };

            reasoningBudget = lib.mkOption {
              type = lib.types.nullOr lib.types.int;
              default = null;
              description = "Default reasoning token budget (-1 for unlimited, or nonnegative).";
            };

            speculative = lib.mkOption {
              type = lib.types.nullOr (lib.types.enum speculativeModes);
              default = null;
              description = "Speculative decoding backend.";
            };

            dflashModel = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "DFlash2 draft model path.";
            };

            dsparkModel = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "DSpark draft model path.";
            };

            mtpModel = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "MTP draft model path.";
            };

            maxPending = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.unsigned;
              default = null;
              description = "Maximum queued requests waiting for a session.";
            };

            maxPendingPerClient = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.unsigned;
              default = null;
              description = "Maximum queued requests per client IP.";
            };

            requestTimeoutMs = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.positive;
              default = null;
              description = "Cancel a request after this duration in milliseconds.";
            };

            stallTimeoutMs = lib.mkOption {
              type = lib.types.nullOr (lib.types.ints.between minStallTimeoutMs 2147483647);
              default = null;
              description = "Exit as device_lost if generation stalls for this many milliseconds (minimum 60000).";
            };

            maxOutputBytes = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.positive;
              default = null;
              description = "Maximum single response size in bytes.";
            };

            maxBufferedOutputBytes = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.positive;
              default = null;
              description = "Maximum buffered output bytes per request.";
            };

            maxBufferedOutputTotal = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.positive;
              default = null;
              description = "Maximum total buffered output bytes across requests.";
            };

            cacheRamBytes = lib.mkOption {
              type = lib.types.nullOr (lib.types.either (lib.types.enum [ "off" ]) lib.types.ints.unsigned);
              default = null;
              description = "RAM prefix cache budget in bytes, 0 for automatic, or \"off\".";
            };

            cacheRamReserveBytes = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.unsigned;
              default = null;
              description = "Host RAM reserved for the OS and other processes in bytes.";
            };

            cacheDisk = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              example = "/var/cache/gufo/llm";
              description = "Persistent disk cache directory owned exclusively by this instance.";
            };

            cacheDiskBytes = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.positive;
              default = null;
              description = "Maximum disk cache size in bytes.";
            };

            cacheDiskStagingBytes = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.positive;
              default = null;
              description = "Disk cache staging buffer size in bytes.";
            };

            logProgress = lib.mkEnableOption "prefill and decode progress logs";

            trace = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "JSON Lines trace file path. Records client prompts and replies.";
            };
          };

          tts = {
            voices = lib.mkOption {
              type = lib.types.attrsOf voiceType;
              default = { };
              description = "Named reference voices for TTS synthesis.";
            };
          };

          image = {
            loras = lib.mkOption {
              type = lib.types.attrsOf lib.types.str;
              default = { };
              description = "Named LoRA adapter paths for image generation.";
            };

            loraDefaults = lib.mkOption {
              type = lib.types.attrsOf lib.types.number;
              default = { };
              description = "Default LoRA scales applied when requests omit loras.";
            };
          };

          embedding = {
            defaultPromptName = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Default prompt name for embedding requests without prompt_name.";
            };
          };

          video = {
            root = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Storage directory for persistent video jobs.";
            };

            manifest = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Pinned H3 manifest override path.";
            };

            ttl = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.positive;
              default = null;
              description = "Completed video artifact TTL in seconds.";
            };
          };

          environment = lib.mkOption {
            type = lib.types.attrsOf lib.types.str;
            default = { };
            description = "Extra environment variables for this instance.";
          };

          environmentFiles = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Runtime environment files loaded by systemd without copying secrets to the Nix store.";
          };

          extraArgs = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Extra command-line arguments appended after modality options.";
          };
        }
        // lib.optionalAttrs includeOpenFirewall {
          openFirewall = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Open this instance's TCP port in the firewall.";
          };
        };
      }
    );

  # Render the exact argument vector passed to `gufo`.
  buildServeArgs =
    inst:
    let
      serverArgs = [
        "serve"
        "--host"
        inst.host
        "--port"
        (toString inst.port)
      ]
      ++ optArg "--sessions" inst.sessions
      ++ optArg "--max-connections" inst.maxConnections
      ++ optArg "--max-request-bytes" inst.maxRequestBytes
      ++ optArg "--log-level" inst.logLevel;

      commonArgs = [
        inst.modality
        "--model"
        inst.model
      ]
      ++ lib.concatMap (name: [
        "--served-model-name"
        name
      ]) inst.servedModelNames
      ++ optArg "--context" inst.context
      ++ optArg "--mmproj" inst.mmproj;

      llmArgs = lib.optionals (inst.modality == "llm") (
        lib.optional inst.llm.enableYarn "--enable-yarn"
        ++ optArg "--max-tokens" inst.llm.maxTokens
        ++ optArg "--temperature" inst.llm.temperature
        ++ optArg "--top-p" inst.llm.topP
        ++ optArg "--top-k" inst.llm.topK
        ++ optArg "--min-p" inst.llm.minP
        ++ optArg "--min-keep" inst.llm.minKeep
        ++ optArg "--seed" inst.llm.seed
        ++ optArg "--repeat-penalty" inst.llm.repeatPenalty
        ++ optArg "--repeat-last-n" inst.llm.repeatLastN
        ++ optArg "--frequency-penalty" inst.llm.frequencyPenalty
        ++ optArg "--presence-penalty" inst.llm.presencePenalty
        ++ optArg "--think" inst.llm.think
        ++ optArg "--reasoning-effort" inst.llm.reasoningEffort
        ++ optArg "--preserve-thinking" inst.llm.preserveThinking
        ++ optArg "--reasoning-budget" inst.llm.reasoningBudget
        ++ optArg "--speculative" inst.llm.speculative
        ++ optArg "--dflash-model" inst.llm.dflashModel
        ++ optArg "--dspark-model" inst.llm.dsparkModel
        ++ optArg "--mtp-model" inst.llm.mtpModel
        ++ optArg "--max-pending" inst.llm.maxPending
        ++ optArg "--max-pending-per-client" inst.llm.maxPendingPerClient
        ++ optArg "--request-timeout-ms" inst.llm.requestTimeoutMs
        ++ optArg "--stall-timeout-ms" inst.llm.stallTimeoutMs
        ++ optArg "--max-output-bytes" inst.llm.maxOutputBytes
        ++ optArg "--max-buffered-output-bytes" inst.llm.maxBufferedOutputBytes
        ++ optArg "--max-buffered-output-total" inst.llm.maxBufferedOutputTotal
        ++ optArg "--cache-ram-bytes" inst.llm.cacheRamBytes
        ++ optArg "--cache-ram-reserve-bytes" inst.llm.cacheRamReserveBytes
        ++ optArg "--cache-disk" inst.llm.cacheDisk
        ++ optArg "--cache-disk-bytes" inst.llm.cacheDiskBytes
        ++ optArg "--cache-disk-staging-bytes" inst.llm.cacheDiskStagingBytes
        ++ lib.optional inst.llm.logProgress "--log-progress"
        ++ optArg "--trace" inst.llm.trace
      );

      ttsArgs = lib.optionals (inst.modality == "tts") (
        lib.concatMap (
          voiceName:
          let
            voice = inst.tts.voices.${voiceName};
          in
          [
            "--voice"
            "${voiceName}=${voice.wav}"
          ]
          ++ lib.optionals (voice.text != null) [
            "--voice-text"
            "${voiceName}=${voice.text}"
          ]
          ++ lib.optionals (voice.language != null) [
            "--voice-lang"
            "${voiceName}=${voice.language}"
          ]
        ) (builtins.attrNames inst.tts.voices)
      );

      imageArgs = lib.optionals (inst.modality == "image") (
        lib.concatMap (loraName: [
          "--lora"
          "${loraName}=${inst.image.loras.${loraName}}"
        ]) (builtins.attrNames inst.image.loras)
        ++ lib.concatMap (loraName: [
          "--lora-default"
          "${loraName}:${toString inst.image.loraDefaults.${loraName}}"
        ]) (builtins.attrNames inst.image.loraDefaults)
      );

      embeddingArgs = lib.optionals (inst.modality == "embedding") (
        optArg "--default-prompt-name" inst.embedding.defaultPromptName
      );

      videoArgs = lib.optionals (inst.modality == "video") (
        optArg "--root" inst.video.root
        ++ optArg "--manifest" inst.video.manifest
        ++ optArg "--ttl" inst.video.ttl
      );
    in
    serverArgs
    ++ commonArgs
    ++ llmArgs
    ++ ttsArgs
    ++ imageArgs
    ++ embeddingArgs
    ++ videoArgs
    ++ inst.extraArgs;

  # Validate all enabled Gufo instances and cross-instance resource ownership.
  validateInstances =
    instances:
    let
      names = builtins.attrNames instances;

      instanceChecks = lib.concatMap (
        name:
        let
          inst = instances.${name};
          prefix = "services.gufo.instances.${name}";
        in
        [
          {
            assertion = builtins.match instanceNamePattern name != null;
            message = "${prefix}: instance name must match ${instanceNamePattern}";
          }
          {
            assertion = inst.model != "";
            message = "${prefix}.model cannot be empty";
          }
          {
            assertion = inst.host != "";
            message = "${prefix}.host cannot be empty";
          }
          {
            assertion = inst.llm.cacheDisk == null || inst.llm.cacheDisk != "";
            message = "${prefix}.llm.cacheDisk cannot be empty";
          }
          {
            assertion = inst.video.root == null || inst.video.root != "";
            message = "${prefix}.video.root cannot be empty";
          }
          {
            assertion = inst.sessions == null || builtins.elem inst.modality sessionModalities;
            message = "${prefix}.sessions is only valid for llm and video modalities";
          }
          {
            assertion = inst.context == null || builtins.elem inst.modality contextModalities;
            message = "${prefix}.context is only valid for llm, tts, asr, and decision modalities";
          }
          {
            assertion = inst.mmproj == null || builtins.elem inst.modality contextModalities;
            message = "${prefix}.mmproj is only valid for llm, tts, asr, and decision modalities";
          }
          {
            assertion = inst.modality == "llm" || !(hasAnyLlm inst.llm);
            message = "${prefix}.llm options are only valid when modality is \"llm\"";
          }
          {
            assertion =
              !inst.llm.logProgress
              || inst.logLevel == null
              || builtins.elem inst.logLevel [
                "info"
                "debug"
              ];
            message = "${prefix}.llm.logProgress requires logLevel \"info\" or \"debug\"";
          }
          {
            assertion = inst.llm.reasoningBudget == null || inst.llm.reasoningBudget >= -1;
            message = "${prefix}.llm.reasoningBudget must be -1 or nonnegative";
          }
          {
            assertion = inst.modality == "tts" || inst.tts.voices == { };
            message = "${prefix}.tts.voices is only valid when modality is \"tts\"";
          }
          {
            assertion = inst.modality == "image" || (inst.image.loras == { } && inst.image.loraDefaults == { });
            message = "${prefix}.image options are only valid when modality is \"image\"";
          }
          {
            assertion = lib.all (lora: builtins.hasAttr lora inst.image.loras) (
              builtins.attrNames inst.image.loraDefaults
            );
            message = "${prefix}.image.loraDefaults must reference adapters defined in image.loras";
          }
          {
            assertion = inst.modality == "embedding" || inst.embedding.defaultPromptName == null;
            message = "${prefix}.embedding.defaultPromptName is only valid when modality is \"embedding\"";
          }
          {
            assertion = inst.modality == "video" || !(hasAnyVideo inst.video);
            message = "${prefix}.video options are only valid when modality is \"video\"";
          }
        ]
      ) names;

      # Detect bind collisions across instances, including wildcard listeners on the same port.
      bindConflicts = lib.concatMap (
        a:
        lib.concatMap (
          b:
          let
            ia = instances.${a};
            ib = instances.${b};
            samePort = ia.port == ib.port;
            hostOverlap =
              ia.host == ib.host || builtins.elem ia.host wildcardHosts || builtins.elem ib.host wildcardHosts;
          in
          lib.optional (a < b && samePort && hostOverlap) {
            assertion = false;
            message = "services.gufo.instances.${a} and ${b} conflict on port ${toString ia.port}";
          }
        ) names
      ) names;

      # Each server owns its disk cache directory exclusively.
      normalizeDir = dir: if dir == "/" then dir else lib.removeSuffix "/" dir;
      cacheDirs = map normalizeDir (
        lib.filter (dir: dir != null) (map (name: instances.${name}.llm.cacheDisk) names)
      );
      cacheConflict = {
        assertion = builtins.length cacheDirs == builtins.length (lib.unique cacheDirs);
        message = "services.gufo.instances cannot share the same llm.cacheDisk directory";
      };

      videoRoots = map normalizeDir (
        lib.filter (dir: dir != null) (map (name: instances.${name}.video.root) names)
      );
      videoRootConflict = {
        assertion = builtins.length videoRoots == builtins.length (lib.unique videoRoots);
        message = "services.gufo.instances cannot share the same video.root directory";
      };
    in
    instanceChecks
    ++ bindConflicts
    ++ [
      cacheConflict
      videoRootConflict
    ];

  # Collect directories that an instance needs write access to.
  writableDirs =
    {
      modelsDir,
      extensionsDir,
      instance,
    }:
    lib.unique (
      [
        modelsDir
        extensionsDir
      ]
      ++ lib.optional (instance.llm.cacheDisk != null) instance.llm.cacheDisk
      ++ lib.optional (instance.video.root != null) instance.video.root
      ++ lib.optional (instance.llm.trace != null) (builtins.dirOf instance.llm.trace)
    );

  # Render a systemd ExecStart/ExecStartPre command with percent specifiers escaped.
  systemdCmd = exe: args: lib.replaceStrings [ "%" ] [ "%%" ] "${exe} ${lib.escapeShellArgs args}";
in
{
  inherit
    buildServeArgs
    mkInstanceType
    modalities
    systemdCmd
    validateInstances
    writableDirs
    ;
}
