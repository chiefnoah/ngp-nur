{
  coreutils,
  fetchFromGitHub,
  gawk,
  lib,
  llvmPackages_18,
  makeBinaryWrapper,
  patchelf,
  python3,
}:

let
  inherit (llvmPackages_18) stdenv;
  llc = lib.getExe' llvmPackages_18.llvm "llc";
  clang = lib.getExe' llvmPackages_18.clang "clang";
  runtimePath = lib.makeBinPath [
    coreutils
    gawk
  ];
in
stdenv.mkDerivation {
  pname = "blood";
  version = "0-unstable-2026-12-12";

  src = fetchFromGitHub {
    owner = "jkindrix";
    repo = "blood";
    rev = "3ceccbd2d0a57d43bf6d45a197fdc90d553eddf2";
    hash = "sha256-NAqWfvIpou2HdM/v6vX0CdPUGhd4opgBZgOspjy/QEk=";
  };

  nativeBuildInputs = [
    llvmPackages_18.llvm
    makeBinaryWrapper
    patchelf
    python3
  ];

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild

    export HOME="$TMPDIR/home"
    export BLOOD_CACHE="$TMPDIR/blood-cache"
    export LLC="${llc}"
    export CLANG="${clang}"
    mkdir -p "$HOME" "$BLOOD_CACHE"

    # Patch the committed x86_64-linux stage0 seed binary so it runs in the build sandbox.
    chmod u+w bootstrap/seed
    patchelf \
      --set-interpreter "$(cat "$NIX_CC/nix-support/dynamic-linker")" \
      --set-rpath "${lib.makeLibraryPath [ stdenv.cc.libc ]}" \
      bootstrap/seed

    # Compile first_gen from selfhost source with sequential codegen to keep peak memory low.
    mkdir -p src/selfhost/build
    (
      cd src/selfhost
      BLOOD_RUST_RUNTIME="$PWD/../../bootstrap/libblood_runtime_blood.a" \
      BLOOD_BUILD_DIR="$PWD/build" \
        ../../bootstrap/seed build main.blood \
        --no-cache --split-modules --no-parallel \
        -o "$PWD/build/first_gen.ll"
    )

    # Build libmprompt and the Blood-native runtime archive from source.
    mkdir -p vendor/libmprompt/build runtime/blood-runtime/build/debug

    "$CLANG" -c -O2 -fPIC \
      -I vendor/libmprompt/include \
      -I vendor/libmprompt/src/mprompt \
      vendor/libmprompt/src/mprompt/main.c \
      -o vendor/libmprompt/build/mprompt.o

    "$CLANG" -c -O2 -fPIC -Wa,--noexecstack \
      vendor/libmprompt/src/mprompt/asm/longjmp_amd64.S \
      -o vendor/libmprompt/build/longjmp_amd64.o

    BLOOD_RUST_RUNTIME="$PWD/bootstrap/libblood_runtime_blood.a" \
      ./src/selfhost/build/first_gen build \
      --emit llvm-ir --no-cache \
      --build-dir "$PWD/runtime/blood-runtime/build" \
      "$PWD/runtime/blood-runtime/lib.blood"

    python3 runtime/blood-runtime/build_runtime.py \
      runtime/blood-runtime/build/debug/lib.ll \
      runtime/blood-runtime/build/debug/lib_clean.ll

    "$LLC" -filetype=obj -relocation-model=pic \
      runtime/blood-runtime/build/debug/lib_clean.ll \
      -o runtime/blood-runtime/build/debug/lib.o

    "$CLANG" -c -O2 -fPIC \
      runtime/blood-runtime/rt_hashmap.c \
      -o runtime/blood-runtime/build/debug/rt_hashmap.o

    "$CLANG" -c -O2 -fPIC \
      -I vendor/libmprompt/include \
      runtime/blood-runtime/rt_mprompt_shim.c \
      -o runtime/blood-runtime/build/debug/rt_mprompt_shim.o

    rm -f runtime/blood-runtime/build/debug/libblood_runtime_blood.a
    "$AR" rcs runtime/blood-runtime/build/debug/libblood_runtime_blood.a \
      runtime/blood-runtime/build/debug/lib.o \
      runtime/blood-runtime/build/debug/rt_hashmap.o \
      runtime/blood-runtime/build/debug/rt_mprompt_shim.o \
      vendor/libmprompt/build/mprompt.o \
      vendor/libmprompt/build/longjmp_amd64.o

    # Relink first_gen against the fresh runtime so no prebuilt bootstrap objects remain.
    "$CLANG" src/selfhost/build/obj/*.o \
      runtime/blood-runtime/build/debug/libblood_runtime_blood.a \
      -Wl,-z,muldefs -lm -ldl -lpthread -pie \
      -o src/selfhost/build/blood

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    install -Dm755 src/selfhost/build/blood "$out/bin/blood"
    install -Dm644 runtime/blood-runtime/build/debug/libblood_runtime_blood.a \
      "$out/lib/blood/libblood_runtime.a"
    cp -R stdlib "$out/lib/blood/stdlib"
    install -Dm644 LICENSE-MIT LICENSE-APACHE -t "$out/share/doc/blood"

    # Set toolchain defaults so blood works without ~/.blood or host LLVM in PATH.
    wrapProgram "$out/bin/blood" \
      --argv0 "$out/bin/.blood-wrapped" \
      --set-default BLOOD_RUST_RUNTIME "$out/lib/blood/libblood_runtime.a" \
      --set-default BLOOD_STDLIB_PATH "$out/lib/blood/stdlib" \
      --set-default LLC "${llc}" \
      --set-default CLANG "${clang}" \
      --prefix PATH : "${runtimePath}"

    runHook postInstall
  '';

  doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  installCheckPhase = ''
    runHook preInstallCheck

    check_home="$TMPDIR/check-home"
    check_work="$TMPDIR/check-work"
    mkdir -p "$check_home" "$check_work"

    # Make sure that the output binary keeps a non-executable stack.
    if readelf -lW "$out/bin/.blood-wrapped" | grep -E 'GNU_STACK.*RWE'; then
      echo 'blood binary has an executable stack' >&2
      exit 1
    fi

    # Run blood with an isolated environment so wrapper defaults are exercised.
    env -i HOME="$check_home" PATH="$out/bin" "$out/bin/blood" version | grep -F 'Blood Compiler'

    cat > "$check_work/smoke.blood" <<'EOF'
    mod std;

    effect Counter {
        op tick() -> i32;
    }

    deep handler Count for Counter {
        let mut n: i32

        return(x) { x }

        op tick() {
            n += 1;
            resume(n)
        }
    }

    fn three_ticks() -> i32 / {Counter} {
        perform Counter.tick();
        perform Counter.tick();
        perform Counter.tick()
    }

    fn main() -> i32 {
        let total: i32 = with Count { n: 0 } handle { three_ticks() };
        let mut map: HashMap<i32, i32> = HashMap.new();
        map.insert(1, clamp(total, 1, 9));
        match map.get(&1) {
            Option.Some(v) => { println_int(v); }
            Option.None => { return 1; }
        }
        0
    }
    EOF

    env -i HOME="$check_home" PATH="$out/bin" \
      "$out/bin/blood" check "$check_work/smoke.blood"

    smoke_out="$(env -i HOME="$check_home" PATH="$out/bin" \
      "$out/bin/blood" run --no-cache --build-dir "$check_work/build" "$check_work/smoke.blood")"
    test "$smoke_out" = 3

    cat > "$check_work/bad_effect.blood" <<'EOF'
    effect Counter {
        op tick() -> i32;
    }

    fn undeclared() -> i32 {
        perform Counter.tick()
    }

    fn main() -> i32 {
        0
    }
    EOF

    if env -i HOME="$check_home" PATH="$out/bin" \
      "$out/bin/blood" check "$check_work/bad_effect.blood" > /dev/null 2>&1; then
      echo 'blood check accepted an undeclared effect' >&2
      exit 1
    fi

    runHook postInstallCheck
  '';

  passthru.updateScript = ./update.rc;

  meta = {
    description = "Self-hosted compiler for the Blood research systems language";
    homepage = "https://github.com/jkindrix/blood";
    license = with lib.licenses; [
      asl20
      mit
    ];
    mainProgram = "blood";
    platforms = [ "x86_64-linux" ];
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
