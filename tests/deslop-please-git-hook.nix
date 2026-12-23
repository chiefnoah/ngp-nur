{
  pkgs,
  pre-commit-hooks,
  deslop-please,
}:
let
  system = pkgs.stdenv.hostPlatform.system;

  cleanRepo = pkgs.runCommand "deslop-please-clean-repo" { } ''
    mkdir -p "$out/src"
    cat > "$out/Cargo.toml" <<'EOF'
    [package]
    name = "clean"
    version = "0.1.0"
    edition = "2024"
    EOF
    cat > "$out/src/lib.rs" <<'EOF'
    pub fn add(a: i32, b: i32) -> i32 {
        a + b
    }
    EOF
  '';

  sloppyRepo = pkgs.runCommand "deslop-please-sloppy-repo" { } ''
    mkdir -p "$out/src"
    cat > "$out/Cargo.toml" <<'EOF'
    [package]
    name = "sloppy"
    version = "0.1.0"
    edition = "2024"
    EOF
    cat > "$out/src/lib.rs" <<'EOF'
    pub mod a;
    pub mod b;
    EOF
    cat > "$out/src/a.rs" <<'EOF'
    use crate::b;

    pub fn alpha() -> i32 {
        b::beta()
    }
    EOF
    cat > "$out/src/b.rs" <<'EOF'
    use crate::a;

    pub fn beta() -> i32 {
        a::alpha()
    }
    EOF
  '';

  allowedRepo = pkgs.runCommand "deslop-please-allowed-repo" { } ''
    cp -r ${sloppyRepo} "$out"
    chmod -R u+w "$out"
    cat > "$out/.deslop-please.allow" <<'EOF'
    module-cycle sloppy::a,sloppy::b
    EOF
  '';

  cleanCheck = pre-commit-hooks.lib.${system}.run {
    src = cleanRepo;
    imports = [ ../git-hooks-modules/deslop-please.nix ];
    hooks.deslop-please = {
      enable = true;
      package = deslop-please;
    };
  };

  allowedCheck = pre-commit-hooks.lib.${system}.run {
    src = allowedRepo;
    imports = [ ../git-hooks-modules/deslop-please.nix ];
    hooks.deslop-please = {
      enable = true;
      package = deslop-please;
      settings.allow = ".deslop-please.allow";
    };
  };

  configuredCheck = pre-commit-hooks.lib.${system}.run {
    src = cleanRepo;
    imports = [ ../git-hooks-modules/deslop-please.nix ];
    hooks.deslop-please = {
      enable = true;
      package = deslop-please;
      settings = {
        scope = "clean";
        allow = ".deslop-please.allow";
        ignore = [
          "wide-directory"
          "long-file"
        ];
        languages = [ "rust" ];
        target = "x86_64-unknown-linux-gnu";
        features = [
          "a"
          "b"
        ];
        allFeatures = true;
        noDefaultFeatures = true;
        format = "json";
      };
    };
  };

  hookEntry = cleanCheck.config.hooks.deslop-please.entry;
  configuredEntry = configuredCheck.config.hooks.deslop-please.entry;
in
pkgs.runCommand "deslop-please-git-hook-test"
  {
    nativeBuildInputs = [
      pkgs.gnugrep
      pkgs.jq
    ];
  }
  ''
    # Build-time dependencies confirm clean and allowlisted git-hooks.nix runs pass.
    test -d ${cleanCheck}
    test -d ${allowedCheck}

    # Confirm the generated hook catches a module cycle in a sloppy Rust crate.
    export HOME=$(mktemp -d)
    work=$(mktemp -d)
    cp -r ${sloppyRepo}/. "$work"
    chmod -R u+w "$work"
    set +e
    output=$(cd "$work" && ${hookEntry} 2>&1)
    status=$?
    set -e
    if [ "$status" -ne 1 ]; then
      echo "expected deslop-please hook to exit 1 on sloppy code, got $status" >&2
      echo "$output" >&2
      exit 1
    fi
    echo "$output" | grep -F 'error[module-cycle]'

    # Confirm settings serialize into the wrapper script with flags before scope.
    grep -F -- '--allow .deslop-please.allow' ${configuredEntry}
    grep -F -- '--ignore wide-directory,long-file' ${configuredEntry}
    grep -F -- '--lang rust' ${configuredEntry}
    grep -F -- '--target x86_64-unknown-linux-gnu' ${configuredEntry}
    grep -F -- '--features a,b' ${configuredEntry}
    grep -F -- '--all-features' ${configuredEntry}
    grep -F -- '--no-default-features' ${configuredEntry}
    grep -F -- '--json' ${configuredEntry}
    grep -F -- '"$@" clean' ${configuredEntry}

    # Confirm pre-commit config disables filename passing, runs serially, and filters files.
    grep -v '^#' ${cleanCheck.config.configFile} |
      jq -e '
        .repos[0].hooks[]
        | select(.id == "deslop-please")
        | .files as $re
        | .pass_filenames == false
          and .require_serial == true
          and ("src/lib.rs" | test($re))
          and ("Cargo.toml" | test($re))
          and (("flake.nix" | test($re)) | not)
      '

    grep -v '^#' ${configuredCheck.config.configFile} |
      jq -e '
        .repos[0].hooks[]
        | select(.id == "deslop-please")
        | .files as $re
        | ("Cargo.toml" | test($re))
          and ("src/lib.rs" | test($re))
          and (".deslop-please.allow" | test($re))
          and (("main.go" | test($re)) | not)
      '

    touch "$out"
  ''
