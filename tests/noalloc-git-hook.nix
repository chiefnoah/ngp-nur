{
  pkgs,
  pre-commit-hooks,
  noalloc,
}:
let
  system = pkgs.stdenv.hostPlatform.system;

  cleanGoSrc = pkgs.writeTextFile {
    name = "noalloc-clean-go-src";
    destination = "/main.go";
    text = ''
      package clean

      //noalloc:root
      func Add(a, b int) int {
      	return a + b
      }
    '';
  };

  cleanRepo = pkgs.runCommand "noalloc-clean-repo" { } ''
    mkdir -p "$out"
    cat > "$out/go.mod" <<'EOF'
    module example.com/clean

    go 1.27.0
    EOF
    cp ${cleanGoSrc}/main.go "$out/main.go"
  '';

  allocatingRepo = pkgs.runCommand "noalloc-allocating-repo" { } ''
    mkdir -p "$out"
    cat > "$out/go.mod" <<'EOF'
    module example.com/allocating

    go 1.27.0
    EOF
    cat > "$out/main.go" <<'EOF'
    package allocating

    //noalloc:root
    func Bad(n int) []int {
    	return make([]int, n)
    }
    EOF
  '';

  cleanCheck = pre-commit-hooks.lib.${system}.run {
    src = cleanRepo;
    imports = [ ../git-hooks-modules/noalloc.nix ];
    hooks.noalloc = {
      enable = true;
      package = noalloc;
    };
  };

  configuredCheck = pre-commit-hooks.lib.${system}.run {
    src = cleanRepo;
    imports = [ ../git-hooks-modules/noalloc.nix ];
    hooks.noalloc = {
      enable = true;
      package = noalloc;
      settings = {
        dir = ".";
        packages = [ "./..." ];
        baseline = "noalloc.baseline";
        exemptions = "noalloc.exemptions";
        kinds = [
          "setup"
          "cold"
        ];
        lineOnly = [ "cold" ];
        requireEquivalents = true;
      };
    };
  };

  hookEntry = cleanCheck.config.hooks.noalloc.entry;
  configuredEntry = configuredCheck.config.hooks.noalloc.entry;
in
pkgs.runCommand "noalloc-git-hook-test"
  {
    nativeBuildInputs = [
      pkgs.gnugrep
      pkgs.jq
    ];
  }
  ''
    # Build-time dependency ensures the full git-hooks.nix run passes on clean Go code.
    test -d ${cleanCheck}

    # Verify the generated hook catches an allocation in an allocating Go module.
    export HOME=$(mktemp -d)
    work=$(mktemp -d)
    cp -r ${allocatingRepo}/. "$work"
    chmod -R u+w "$work"
    set +e
    output=$(cd "$work" && ${hookEntry} 2>&1)
    status=$?
    set -e
    if [ "$status" -ne 1 ]; then
      echo "expected noalloc hook to exit 1 on allocating code, got $status" >&2
      echo "$output" >&2
      exit 1
    fi
    echo "$output" | grep -F 'make([]int, n) escapes to heap'

    # Verify settings serialize into the wrapper script with flags before packages.
    grep -F -- '-C .' ${configuredEntry}
    grep -F -- '-baseline noalloc.baseline' ${configuredEntry}
    grep -F -- '-exemptions noalloc.exemptions' ${configuredEntry}
    grep -F -- '-kinds setup,cold' ${configuredEntry}
    grep -F -- '-line-only cold' ${configuredEntry}
    grep -F -- '-require-equivalents' ${configuredEntry}
    grep -F -- '"$@" ./...' ${configuredEntry}

    # Verify pre-commit config disables filename passing and runs serially on Go files.
    grep -v '^#' ${cleanCheck.config.configFile} |
      jq -e '.repos[0].hooks[] | select(.id == "noalloc") | .pass_filenames == false and .require_serial == true and .files == "\\.go$"'

    touch "$out"
  ''
