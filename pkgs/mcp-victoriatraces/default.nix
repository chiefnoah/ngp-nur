{
  fetchurl,
  lib,
  stdenv,
  gnutar,
}:

let
  version = "1.7.0";
  artifacts = {
    "aarch64-darwin" = {
      os = "Darwin";
      arch = "arm64";
      hash = "sha256-c682MLz9pUU0/MVtfOV36Nwtt9830frB9c/5NvYNNKo=";
    };
    "aarch64-linux" = {
      os = "Linux";
      arch = "arm64";
      hash = "sha256-yYT/L2pTGPqWZ2injGIfgSXJCiU5lgubHRpunhkdU6w=";
    };
    "x86_64-linux" = {
      os = "Linux";
      arch = "x86_64";
      hash = "sha256-VeQnZjuM5yMaNdkUL4qn445tc0ZrWOAqvC9AsIK/xvM=";
    };
    "x86_64-darwin" = {
      os = "Darwin";
      arch = "x86_64";
      hash = "sha256-v0vowOQwSpcThPIgb1kblCit2pZ/D99aaYDWmeAogAY=";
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
