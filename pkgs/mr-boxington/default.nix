{
  aws-lc,
  cmake,
  fetchFromGitHub,
  installShellFiles,
  lib,
  makeWrapper,
  pkg-config,
  rustPlatform,
  stdenv,
  zstd,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "mr-boxington";
  version = "2.6.0";

  src = fetchFromGitHub {
    owner = "jdx";
    repo = "mr-boxington";
    tag = "v${finalAttrs.version}";
    hash = "sha256-8FL/xnesy+VSmwBOQhhADYA2tu/xF3/cSvZW42p8Epk=";
  };

  cargoHash = "sha256-h+A+/soxo9ViIEb3maYxnmUjarJCjFOXqBPj8UG18SA=";
  cargoBuildFlags = [ "--package=mbx" ];

  nativeBuildInputs = [
    cmake
    installShellFiles
    makeWrapper
    pkg-config
  ];

  buildInputs = [
    aws-lc
    zstd
  ];

  dontUseCmakeConfigure = true;

  # Install the Cargo shim outside bin/ so installing mbx does not wrap cargo implicitly.
  postInstall = ''
    makeWrapper "$out/bin/mbx" "$out/libexec/mbx/cargo" \
      --set MBX_CARGO_SHIM_MODE 1 \
      --set MBX_CARGO_SHIM_PATH "$out/libexec/mbx/cargo"
  ''
  + lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
    installShellCompletion --cmd mbx \
      --bash <("$out/bin/mbx" completion bash) \
      --fish <("$out/bin/mbx" completion fish) \
      --zsh <("$out/bin/mbx" completion zsh)
  '';

  # Integration tests build fixture projects and require registry access.
  doCheck = false;
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck

    "$out/bin/mbx" --version | grep -F "mbx ${finalAttrs.version}"
    test -x "$out/libexec/mbx/cargo"

    runHook postInstallCheck
  '';

  meta = {
    description = "Shared build cache for Rust projects";
    homepage = "https://github.com/jdx/mr-boxington";
    changelog = "https://github.com/jdx/mr-boxington/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "mbx";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "x86_64-darwin"
      "aarch64-darwin"
    ];
  };
})
