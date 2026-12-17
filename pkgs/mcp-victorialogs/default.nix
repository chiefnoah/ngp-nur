{
  fetchurl,
  lib,
  stdenv,
  gnutar,
}:

let
  version = "1.11.0";
  artifacts = {
    "aarch64-darwin" = {
      os = "Darwin";
      arch = "arm64";
      hash = "sha256-pfR0iHpoBZmwxH91WmK1zcAJRm4Gx76AWWerbSC8/WU=";
    };
    "aarch64-linux" = {
      os = "Linux";
      arch = "arm64";
      hash = "sha256-uui2967HKm4cT+b8g1UrvsNWMvqCFF3IPqD8oF5Vp5I=";
    };
    "x86_64-linux" = {
      os = "Linux";
      arch = "x86_64";
      hash = "sha256-aq2Exwejlbf8+ijf9qQ2lUNEk40QDULg6z+t3TqkEVE=";
    };
    "x86_64-darwin" = {
      os = "Darwin";
      arch = "x86_64";
      hash = "sha256-/o+iiwFQKKRQCcWi9l/GolplhypmCZLP+ho1gTy+fbw=";
    };
  };
  artifact = artifacts.${stdenv.hostPlatform.system};
in
stdenv.mkDerivation {
  pname = "mcp-victorialogs";
  inherit version;

  src = fetchurl {
    url = "https://github.com/VictoriaMetrics/mcp-victorialogs/releases/download/v${version}/mcp-victorialogs_${artifact.os}_${artifact.arch}.tar.gz";
    inherit (artifact) hash;
  };

  nativeBuildInputs = [ gnutar ];
  dontUnpack = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin
    tar -xzf $src -C $out/bin mcp-victorialogs

    runHook postInstall
  '';

  doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  installCheckPhase = ''
    export VL_INSTANCE_ENTRYPOINT=http://127.0.0.1:9428
    $out/bin/mcp-victorialogs --version
  '';

  meta = {
    description = "MCP server for VictoriaLogs";
    homepage = "https://github.com/VictoriaMetrics/mcp-victorialogs";
    license = lib.licenses.asl20;
    mainProgram = "mcp-victorialogs";
    platforms = builtins.attrNames artifacts;
  };
}
