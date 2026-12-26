{
  fetchFromGitHub,
  lib,
  rustPlatform,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "rust-glancer";
  version = "0.6.0";

  src = fetchFromGitHub {
    owner = "rust-glancer";
    repo = "rust-glancer";
    tag = "v${finalAttrs.version}";
    hash = "sha256-cJO9QiIUTYvSI0nEz44bR2wZxy/7oFAnnkEoH1iZcDo=";
  };

  cargoHash = "sha256-4y/OcWl+Us0uAjQRoHGeRrZ16BaC1I0E0uEAEF2NacI=";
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
