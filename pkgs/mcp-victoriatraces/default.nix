{
  fetchurl,
  lib,
  stdenv,
  gnutar,
}:

let
  version = "1.6.0";
  artifacts = {
    "aarch64-darwin" = {
      os = "Darwin";
      arch = "arm64";
      hash = "sha256-6GFe3KSkyQ0eKW3aSMfjM2rxjNTmdK0AZ6cKnnknpRs=";
    };
    "aarch64-linux" = {
      os = "Linux";
      arch = "arm64";
      hash = "sha256-ATadLit72bVBaTjklR10ji1ie9u4so4EaHi9E90zGyo=";
    };
    "x86_64-linux" = {
      os = "Linux";
      arch = "x86_64";
      hash = "sha256-bO9tADBkGcjrjNpmP71mSXMrgszuU0xEbi2dJZfAuG4=";
    };
    "x86_64-darwin" = {
      os = "Darwin";
      arch = "x86_64";
      hash = "sha256-tprNHlWl2sMX39CablQakRH0JQvEqDhhrzTSTRc5tJA=";
    };
  };
  artifact = artifacts.${stdenv.hostPlatform.system};
in
stdenv.mkDerivation {
  pname = "mcp-victoriatraces";
  inherit version;

  src = fetchurl {
    url = "https://github.com/VictoriaMetrics/mcp-victoriatraces/releases/download/v${version}/mcp-victoriatraces_${artifact.os}_${artifact.arch}.tar.gz";
    inherit (artifact) hash;
  };

  nativeBuildInputs = [ gnutar ];
  dontUnpack = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin
    tar -xzf $src -C $out/bin mcp-victoriatraces

    runHook postInstall
  '';

  doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  installCheckPhase = ''
    export VT_INSTANCE_ENTRYPOINT=http://127.0.0.1:10428
    $out/bin/mcp-victoriatraces --version
  '';

  meta = {
    description = "MCP server for VictoriaTraces";
    homepage = "https://github.com/VictoriaMetrics/mcp-victoriatraces";
    license = lib.licenses.asl20;
    mainProgram = "mcp-victoriatraces";
    platforms = builtins.attrNames artifacts;
  };
}
