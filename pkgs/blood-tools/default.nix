{
  fetchFromGitHub,
  lib,
  libffi,
  libssh2,
  libxml2,
  llvmPackages_18,
  ncurses,
  openssl,
  pkg-config,
  rustPlatform,
  sqlite,
  stdenv,
  zlib,
  zstd,
}:

rustPlatform.buildRustPackage {
  pname = "blood-tools";
  version = "0-unstable-2026-12-12";

  src = fetchFromGitHub {
    owner = "jkindrix";
    repo = "blood";
    rev = "3ceccbd2d0a57d43bf6d45a197fdc90d553eddf2";
    hash = "sha256-NAqWfvIpou2HdM/v6vX0CdPUGhd4opgBZgOspjy/QEk=";
  };

  cargoRoot = "src/bootstrap";
  buildAndTestSubdir = "src/bootstrap";
  cargoHash = "sha256-UarKv3WdJvqUEaFbu60AgII5ZbkepYPdIYubVo842+k=";

  nativeBuildInputs = [
    pkg-config
  ];

  buildInputs = [
    libffi
    libssh2
    libxml2
    llvmPackages_18.llvm
    ncurses
    openssl
    sqlite
    zlib
    zstd
  ];

  env = {
    LLVM_SYS_181_PREFIX = "${llvmPackages_18.llvm.dev}";
  };

  # Remove the stale nested workspace manifest so cargo-auditable resolves src/bootstrap/Cargo.toml.
  postPatch = ''
    rm src/bootstrap/blood-tools/Cargo.toml
  '';

  # libgit2-sys 0.17 requires libgit2 < 1.9 while nixpkgs carries newer versions.
  postConfigure = ''
    export LIBGIT2_NO_VENDOR=0
  '';

  # Build only the companion tools so bin/blood does not collide with the self-hosted blood package.
  cargoBuildFlags = [
    "--package=blood-lsp"
    "--package=blood-fmt"
    "--package=blood-ucm"
  ];
  cargoTestFlags = [
    "--package=blood-lsp"
    "--package=blood-fmt"
    "--package=blood-ucm"
  ];

  postInstall = ''
    install -Dm644 LICENSE-MIT LICENSE-APACHE -t "$out/share/doc/blood-tools"
  '';

  doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  installCheckPhase = ''
    runHook preInstallCheck

    "$out/bin/blood-fmt" --version | grep -F 'blood-fmt'
    "$out/bin/blood-ucm" --version | grep -F 'blood-ucm'

    # Make sure that blood-fmt formats input, prints default config, and fails --check on unformatted input.
    printf 'fn main(){let x=1+2}\n' | "$out/bin/blood-fmt" stdin | grep -F 'fn main()'
    "$out/bin/blood-fmt" config | grep -F '"max_width"'
    if printf 'fn main(){let x=1+2}\n' | "$out/bin/blood-fmt" --check stdin > /dev/null 2>&1; then
      echo 'blood-fmt --check accepted unformatted input' >&2
      exit 1
    fi

    # Make sure that blood-ucm initializes a codebase, reads statistics, and fails on a missing codebase.
    ucm_dir="$TMPDIR/ucm-codebase"
    "$out/bin/blood-ucm" --codebase "$ucm_dir" init smoke
    "$out/bin/blood-ucm" --codebase "$ucm_dir" stats | grep -F 'Codebase Statistics:'
    if "$out/bin/blood-ucm" --codebase "$TMPDIR/missing-codebase" stats > /dev/null 2>&1; then
      echo 'blood-ucm opened a nonexistent codebase' >&2
      exit 1
    fi

    # Make sure that blood-lsp responds to an LSP initialize request.
    init_req='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"capabilities":{}}}'
    printf 'Content-Length: %d\r\n\r\n%s' "''${#init_req}" "$init_req" \
      | "$out/bin/blood-lsp" | grep -F '"name":"blood-lsp"'

    runHook postInstallCheck
  '';

  passthru.updateScript = ./update.rc;

  meta = {
    description = "Language server, formatter, and codebase manager for Blood";
    homepage = "https://github.com/jkindrix/blood";
    license = with lib.licenses; [
      asl20
      mit
    ];
    mainProgram = "blood-lsp";
    platforms = lib.platforms.unix;
    maintainers = [
      {
        email = "noah@packetlost.dev";
        github = "chiefnoah";
        githubId = 3588683;
        name = "Noah Pederson";
      }
    ];
  };
}
