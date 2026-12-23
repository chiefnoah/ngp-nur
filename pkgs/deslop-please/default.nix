{
  fetchFromGitHub,
  lib,
  rustPlatform,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "deslop-please";
  version = "0.3.0";

  src = fetchFromGitHub {
    owner = "deterministic-machines";
    repo = "deslop-please";
    tag = "v${finalAttrs.version}";
    hash = "sha256-2PMdXnowFaN6Yu9RRt7ebJ4aj9dereJhphzXENFe8gY=";
  };

  cargoHash = "sha256-xUSAnDd8aKtis2ZsdsaU9lMTUCyutG1A50C2zyQOnKM=";

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck

    "$out/bin/deslop-please" --version | grep -F "deslop-please ${finalAttrs.version}"

    runHook postInstallCheck
  '';

  meta = {
    description = "Opinionated linter to remove sloppy code: deep modules, narrow interfaces";
    homepage = "https://github.com/deterministic-machines/deslop-please";
    changelog = "https://github.com/deterministic-machines/deslop-please/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "deslop-please";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "x86_64-darwin"
      "aarch64-darwin"
    ];
  };
})
