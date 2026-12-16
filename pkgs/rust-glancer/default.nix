{
  fetchFromGitHub,
  lib,
  rustPlatform,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "rust-glancer";
  version = "0.5.3";

  src = fetchFromGitHub {
    owner = "rust-glancer";
    repo = "rust-glancer";
    tag = "v${finalAttrs.version}";
    hash = "sha256-DJMxxPmVKxRSvAn4n4FlvFIQpUsdDy41ShpQJVIMASA=";
  };

  cargoHash = "sha256-IkKOdQwb5xjzgdPzSBhN9771HaSTDjZr31EaPzZLsTc=";
  cargoBuildFlags = [ "--package=rust-glancer" ];
  cargoTestFlags = [ "--package=rust-glancer" ];

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck

    $out/bin/rust-glancer --version | grep -F 'rust-glancer ${finalAttrs.version}'

    runHook postInstallCheck
  '';

  meta = {
    description = "Lightweight Rust language server";
    homepage = "https://github.com/rust-glancer/rust-glancer";
    changelog = "https://github.com/rust-glancer/rust-glancer/blob/v${finalAttrs.version}/CHANGELOG.md";
    license = with lib.licenses; [
      asl20
      mit
    ];
    mainProgram = "rust-glancer";
  };
})
