{
  buildGoModule,
  fetchFromGitHub,
  go,
  lib,
  makeBinaryWrapper,
}:

buildGoModule {
  pname = "noalloc";
  version = "0-unstable-2026-12-21";

  src = fetchFromGitHub {
    owner = "theconsensuslabs";
    repo = "noalloc";
    rev = "9c0b54cc7e401b296c0564d95943fa31cf38f0d6";
    hash = "sha256-ERAFqnNqA+1mmngrgiY+jvcVkOdBJRwQqmYcXMlDpRU=";
  };

  vendorHash = "sha256-QbyfSbLRzVPw1Ah8Ox2mwHjALXL8c8fTPHc8m6zAFK4=";

  allowGoReference = true;

  subPackages = [
    "cmd/noalloc"
    "cmd/jsongen"
  ];

  nativeBuildInputs = [ makeBinaryWrapper ];

  preCheck = ''
    export HOME=$(mktemp -d)
  '';

  # noalloc invokes go at runtime; keep caller PATH first and fall back to nixpkgs go.
  postFixup = ''
    wrapProgram $out/bin/noalloc \
      --suffix PATH : ${lib.makeBinPath [ go ]}
  '';

  meta = {
    description = "Tooling and libraries to enforce zero heap allocations in Go";
    homepage = "https://github.com/theconsensuslabs/noalloc";
    license = lib.licenses.mit;
    mainProgram = "noalloc";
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
