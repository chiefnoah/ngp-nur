# ngp-nur

**chiefnoah's [NUR](https://github.com/nix-community/NUR) package repository.**

## Packages

This repository currently exports:

- `blood`
- `blood-tools`
- `chicago95-theme`
- `celld`
- `deslop-please`
- `dir2opds`
- `dnscontrol`
- `foundryvtt_14_367`
- `fx`
- `gufo` (`x86_64-linux` flake output)
- `gufo-sdk` (`x86_64-linux` flake output)
- `janet-lsp`
- `memphis98-icon-theme`
- `mr-boxington`
- `noalloc`
- `opencode-v2`
- `rc2`
- `rea`
- `retro-5-classic98-openbox-theme`
- `windows-classic-theme`
- `windows98-lxqt-theme`
- `rcsh-language-server`
- `tree-sitter-rcsh`

## Usage

After this repository is registered in community NUR as `chiefnoah`, packages can
be installed from the NUR namespace:

```console
nix shell github:nix-community/NUR#legacyPackages.x86_64-linux.repos.chiefnoah.rcsh-language-server
```

Or from a NixOS configuration using the NUR overlay:

```nix
environment.systemPackages = [
  pkgs.nur.repos.chiefnoah.rcsh-language-server
];
```

### Blood

The `blood` package provides the self-hosted compiler, runtime archive, and standard library for the Blood language.
The wrapper sets default paths for the runtime, standard library, and LLVM 18 tools, so `blood` runs without setup in `~/.blood`.
The self-hosted compiler targets `x86_64-linux` only.

The `blood-tools` package provides `blood-lsp` (the LSP server), `blood-fmt` (the formatter), and `blood-ucm` (the codebase manager).
You can install both packages together without file conflicts.

```console
nix build .#blood .#blood-tools
nix run .#blood -- version
./pkgs/blood/update.rc
./pkgs/blood-tools/update.rc
```

Blood has no background service and no default user configuration file.
No NixOS module or Home Manager module is necessary.
Add `blood` and `blood-tools` to `environment.systemPackages` or `home.packages`.
Configure your editor to use `blood-lsp` and `blood-fmt`.

### rc2

`rc2` provides a Plan 9 rc shell with UNIX extensions and structured CLI arguments.
It uses this repository's `goose` compiler, which also builds `goose-lsp`.
The current Goose pin matches rc2's compiler pin. rc2 adds no separate Goose or Nixpkgs input.

```console
nix build .#rc2
nix run .#rc2 -- -c 'echo hello'
./pkgs/rc2/update.rc
node tests/rc2-update.mjs
```

The package installs Bash, Fish, and Zsh completions. The `mk update` target updates its source pin.

### REA

The `rea` package provides the `rea` and `rea-agents` commands, the stdio MCP
server, and the bundled skill. It pins the npm release and runtime dependencies.

```console
nix run github:chiefnoah/ngp-nur#rea -- --help
```

REA uses environment variables and client-specific MCP configuration, not a
standalone configuration file. No separate Home Manager module is necessary.
Use the existing OpenCode module:

```nix
{ inputs, pkgs, ... }:
let
  rea = inputs.ngp-nur.packages.${pkgs.stdenv.hostPlatform.system}.rea;
in
{
  home.packages = [ rea ];
  programs.opencode = {
    enable = true;
    settings.mcp.rea = {
      type = "local";
      command = [ "${rea}/bin/rea" "mcp" ];
      enabled = true;
    };
  };
}
```

For other MCP clients, set the command to `${rea}/bin/rea` and the arguments
to `[ "mcp" ]`. Pass provider environment variables through that client.
For an existing Ghidra installation, set `GHIDRA_INSTALL_DIR` and `JAVA_HOME`.

The package does not install analysis providers or change agent configuration.
Static JavaScript analysis needs no provider. Native analysis requires a separate
Hopper, Ghidra, or IDA installation. Use Nix to update the package, not `rea update`.
Avoid `rea setup` for Home Manager-managed client files because it edits those files
and registers an npm command instead of the Nix executable.

## NixOS Modules

### celld

The `celld` module runs named celld application fleets as hardened systemd
services. By default, all instances share one native, single-node Garage
service and its credentials. Each instance gets a bucket matching its name. No
container runtime is used:

```nix
{ inputs, ... }:
{
  imports = [ inputs.ngp-nur.nixosModules.celld ];

  services.celld.instances.hello = {
    port = 8082;
    projects.hello = ./worker;
    primaryProject = "hello";
  };
}
```

The project directory must contain `wrangler.json` or `wrangler.jsonc`. It is
copied to the Nix store, deployed before celld starts, and redeployed when its
source changes. Do not put secrets in project sources because Nix store paths
are readable by local users.

An instance may contain several Wrangler projects connected by service
bindings. Set `primaryProject` to the project that receives incoming requests.
Other projects are deployed first and the primary project is deployed last:

```nix
services.celld.instances.application = {
  port = 8082;
  listenAddress = "0.0.0.0";
  advertise = "odin:8082";

  projects = {
    authentication = {
      root = ./my-application;
      config = "workers/authentication";
    };
    api = {
      root = ./my-application;
      config = "workers/api";
    };
  };
  primaryProject = "api";
};
```

Using a shared source root allows Workers to import packages elsewhere in a
monorepo. A plain path is shorthand for `root = path; config = ".";`.

The shared Garage service listens on `127.0.0.1:3900` by default. Configure it
once through `services.celld.garage`; the module creates every instance bucket
and grants the shared key access automatically:

```nix
services.celld.garage = {
  apiAddress = "127.0.0.1:3900";
  rpcAddress = "127.0.0.1:3901";
  environmentFile = config.age.secrets.celld-garage.path;
};
```

Module-managed Garage has replication factor 1 and provides no redundancy. For
a production fleet, an instance can override the shared default with external
S3-compatible storage:

```nix
{ config, inputs, ... }:
{
  imports = [ inputs.ngp-nur.nixosModules.celld ];

  services.celld.instances.production = {
    port = 8080;
    s3 = {
      bucket = "s3://celld-production";
      endpoint = "https://garage.example.com";
      region = "garage";
    };
    environmentFiles = [ config.age.secrets.celld-s3.path ];
    listenAddress = "0.0.0.0";
    advertise = "node-a.internal:8080";

    projects.api = ./worker;
    primaryProject = "api";
  };
}
```

The S3 credentials file should define `AWS_ACCESS_KEY_ID` and
`AWS_SECRET_ACCESS_KEY`. Instance `environmentFiles` are loaded after the
shared Garage credentials, so they may override credentials for that instance.
Peer traffic is not protected by TLS; advertised addresses should remain on a
trusted private network or encrypted overlay.

### DNSControl

The `dnscontrol` module generates provider-neutral DNSControl configuration and
provides `dnscontrol-preview` and `dnscontrol-push` commands. Import it from the
flake and declare providers and zones:

```nix
{ config, inputs, ... }:
{
  imports = [ inputs.ngp-nur.nixosModules.dnscontrol ];

  ngp.dnscontrol = {
    enable = true;

    environmentFiles = [ config.age.secrets.porkbun.path ];
    providers.porkbun = {
      type = "PORKBUN";
      settings = {
        api_key = "$PORKBUN_API_KEY";
        secret_key = "$PORKBUN_SECRET_API_KEY";
      };
    };

    zones."example.com" = {
      registrar = "porkbun";
      dnsProviders = [ "porkbun" ];
      records = [
        {
          type = "A";
          args = [
            "@"
            "192.0.2.1"
          ];
          ttl = 600;
        }
        {
          type = "MX";
          args = [
            "@"
            10
            "mail.example.com."
          ];
        }
      ];
    };
  };
}
```

Secrets may be supplied as a complete runtime `credentialsFile`, through
`environmentFiles`, or as individual `providers.<name>.secretFiles.<field>`
paths. These options accept runtime strings such as agenix paths and do not copy
secret contents to the Nix store.

Run `sudo dnscontrol-preview` before applying changes with
`sudo dnscontrol-push`. DNS is never changed during NixOS activation. An
optional `ngp.dnscontrol.apply` service and timer can automate pushes after the
configuration has been reviewed.

### Gufo

The `gufo` NixOS module runs named `gufo serve` instances on AMD Strix Halo
(`x86_64-linux`). It exposes GPU and NPU device nodes, sets unlimited locked
memory, restarts on GPU device loss, and wires in upstream
`services.gufo-model-sync`. Configure `https://gufo.cachix.org` to fetch
prebuilt upstream binaries.

```nix
{ inputs, ... }:
{
  imports = [ inputs.ngp-nur.nixosModules.gufo ];

  services.gufo = {
    hostTuning = {
      gttSizeMiB = 121539;
      npuKeepAwake = true;
    };

    instances.llm = {
      model = "qwen3.8-flash-next";
      servedModelNames = [ "qwen" ];
      port = 8080;
      llm.cacheDisk = "/var/cache/gufo/llm";
    };

    instances.embed = {
      modality = "embedding";
      model = "/var/lib/gufo/models/embeddinggemma-2";
      port = 8081;
    };
  };

  services.gufo-model-sync = {
    enable = true;
    models = [ "qwen3-asr" ];
  };
}
```

### mr-boxington

The `mr-boxington` NixOS module installs `mbx`, prepends its Cargo shim to `PATH`
when `wrapCargo` is true, and exports `settings` as `MBX_*` session variables.
Set `enableBuildServer = true` to install `bubblewrap` for SSH build offloading.

```nix
{ inputs, ... }:
{
  imports = [ inputs.ngp-nur.nixosModules.mr-boxington ];

  programs.mr-boxington = {
    enable = true;
    settings = {
      gc.max_total_size = "50GiB";
      scheduler.reserve_cpus = 2;
    };
  };
}
```

Do not put secret tokens in `settings`; set `settings.remote.token_file` to a
runtime path instead. Nested TOML tables such as `linker.profiles` require the
Home Manager module because `mbx` reads no system-wide `config.toml`.

## Home Manager Modules

### Gufo

The `gufo` Home Manager module installs the `gufo` CLI, exports
`GUFO_MODELS_DIR` and `GUFO_EXTENSIONS_DIR`, and runs named user systemd
services on `x86_64-linux`.

```nix
{ config, inputs, ... }:
{
  imports = [ inputs.ngp-nur.homeModules.gufo ];

  programs.gufo.enable = true;

  services.gufo.instances.llm = {
    model = "qwen3.8-flash-next";
    port = 8080;
    llm.cacheDisk = "${config.xdg.cacheHome}/gufo/llm";
  };
}
```

### mr-boxington

The `mr-boxington` Home Manager module installs `mbx`, prepends its Cargo shim
to `home.sessionPath`, and writes `settings` to `mbx/config.toml`. Set
`enableRustAnalyzer = true` to route `rust-analyzer` checks through `mbx`.

```nix
{ inputs, ... }:
{
  imports = [ inputs.ngp-nur.homeModules.mr-boxington ];

  programs.mr-boxington = {
    enable = true;
    enableRustAnalyzer = true;
    settings = {
      gc.max_total_size = "50GiB";
      linker.profiles.dev.default = "rust-lld";
    };
  };
}
```

## nix-darwin Modules

### mr-boxington

The `mr-boxington` nix-darwin module installs `mbx`, prepends its Cargo shim to
`environment.systemPath`, and exports `settings` as `MBX_*` variables.

```nix
{ inputs, ... }:
{
  imports = [ inputs.ngp-nur.darwinModules.mr-boxington ];

  programs.mr-boxington = {
    enable = true;
    settings = {
      gc.max_total_size = "50GiB";
      scheduler.reserve_cpus = 2;
    };
  };
}
```

### deslop-please

The `deslop-please` package provides the `deslop-please` architectural linter for deep modules and narrow interfaces.

```console
nix build .#deslop-please
nix run .#deslop-please -- --help
./pkgs/deslop-please/update.rc
```

This repository also exports a `git-hooks.nix` module at `lib.gitHooksModules.deslop-please`. Import it to run `deslop-please` as a pre-commit hook:

```nix
pre-commit-hooks.lib.${system}.run {
  src = ./.;
  imports = [ inputs.ngp-nur.lib.gitHooksModules.deslop-please ];
  hooks.deslop-please = {
    enable = true;
    settings.allFeatures = true;
  };
}
```

For `flake-parts`, add `inputs.ngp-nur.lib.gitHooksModules.deslop-please` to `perSystem.pre-commit.settings.imports` and set `perSystem.pre-commit.settings.hooks.deslop-please.enable = true`.

### noalloc

The `noalloc` package provides the `noalloc` static analyzer and `jsongen` code generator for zero-allocation Go code.

```console
nix build .#noalloc
nix run .#noalloc -- -h
./pkgs/noalloc/update.rc
```

This repository also exports a `git-hooks.nix` module at `lib.gitHooksModules.noalloc`. Import it to enforce `noalloc` as a pre-commit hook:

```nix
pre-commit-hooks.lib.${system}.run {
  src = ./.;
  imports = [ inputs.ngp-nur.lib.gitHooksModules.noalloc ];
  hooks.noalloc = {
    enable = true;
    settings = {
      packages = [ "./..." ];
      baseline = "noalloc.baseline";
    };
  };
}
```

For `flake-parts`, add `inputs.ngp-nur.lib.gitHooksModules.noalloc` to `perSystem.pre-commit.settings.imports` and set `perSystem.pre-commit.settings.hooks.noalloc.enable = true`.

## Local Checks

Run the same restricted evaluation check used by NUR:

```console
nix-env -f . -qa \* --meta --xml \
  --allowed-uris https://static.rust-lang.org \
  --option restrict-eval true \
  --option allow-import-from-derivation true \
  --drv-path --show-trace \
  -I nixpkgs=$(nix-instantiate --find-file nixpkgs) \
  -I "$PWD"
```

Build cacheable outputs locally:

```console
nix-build ci.nix -A cacheOutputs
```

## Spindle cache uploads

The Spindle build uploads `ci.nix` outputs to Misaki's NCPS cache over HTTPS.
The same cache serves those paths at `https://cache.ngp.computer`.

Set `NIX_CACHE_PUSH_PASSWORD` as a Tangled repository secret before the first
build. Use the `ci` account password from
`/tmp/opencode/nix-cache-push-password`. Remove that local file after you save
the secret in Tangled.

Deploy the Misaki configuration from `~/repos/nixos` before you run this
workflow. Its `nix-cache-push.age` file holds the hashed Basic auth password.

Spindle passes repository secrets to every workflow step. This workflow runs
on pushes, schedules, and manual requests; it does not run on pull requests.
Odin's Spindle workflow timeout is two hours for the three nixpkgs builds.

## Registering With NUR

Open a pull request against `nix-community/NUR` that adds this repository to
`repos.json`:

```json
{
  "repos": {
    "chiefnoah": {
      "url": "https://github.com/chiefnoah/ngp-nur"
    }
  }
}
```

Only commit the `repos.json` change in the NUR pull request. The community NUR
automation updates `repos.json.lock`.
