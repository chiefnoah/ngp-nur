# This file describes your repository contents.
# It should return a set of nix derivations
# and optionally the special attributes `lib`, `overlays`,
# `nixosModules`, `homeModules`, `darwinModules` and `flakeModules`.
# It should NOT import <nixpkgs>. Instead, you should take pkgs as an argument.
# Having pkgs default to <nixpkgs> is fine though, and it lets you use short
# commands such as:
#     nix-build -A mypackage

{
  pkgs ? import <nixpkgs> { },
  gufo ? null,
  gufo-sdk ? null,
  tranquil-pds ? pkgs.tranquil-pds,
}:

let
  goose = pkgs.callPackage ./pkgs/goose { };
in
{
  # The `lib`, `overlays`, `nixosModules`, `homeModules`,
  # `darwinModules` and `flakeModules` names are special
  lib = import ./lib { inherit pkgs; }; # functions
  nixosModules = import ./nixos-modules; # NixOS modules
  homeModules = import ./home-modules; # Home Manager modules
  darwinModules = import ./darwin-modules; # nix-darwin modules
  # flakeModules = { }; # flake-parts modules
  overlays = import ./overlays; # nixpkgs overlays

  blood = pkgs.callPackage ./pkgs/blood { };
  blood-tools = pkgs.callPackage ./pkgs/blood-tools { };
  chicago95-theme = pkgs.callPackage ./pkgs/chicago95-theme { };
  celld = pkgs.callPackage ./pkgs/celld { };
  deslop-please = pkgs.callPackage ./pkgs/deslop-please { };
  dnscontrol = pkgs.callPackage ./pkgs/dnscontrol { };
  dir2opds = pkgs.callPackage ./pkgs/dir2opds { };
  koreader-sync-server = pkgs.callPackage ./pkgs/koreader-sync-server { };
  foundryvtt_14_367 = pkgs.callPackage ./pkgs/foundryvtt-14.367 { };
  fx = pkgs.callPackage ./pkgs/fx { };
  inherit goose;
  goose-lsp = pkgs.callPackage ./pkgs/goose-lsp { inherit goose; };
  janet-lsp = pkgs.callPackage ./pkgs/janet-lsp { };
  macos9-platinum-theme = pkgs.callPackage ./pkgs/macos9-platinum-theme { };
  memphis98-icon-theme = pkgs.callPackage ./pkgs/memphis98-icon-theme { };
  mcp-victorialogs = pkgs.callPackage ./pkgs/mcp-victorialogs { };
  mcp-victoriatraces = pkgs.callPackage ./pkgs/mcp-victoriatraces { };
  mr-boxington = pkgs.callPackage ./pkgs/mr-boxington { };
  noalloc = pkgs.callPackage ./pkgs/noalloc { };
  retro-5-classic98-openbox-theme = pkgs.callPackage ./pkgs/retro-5-classic98-openbox-theme { };
  windows-classic-theme = pkgs.callPackage ./pkgs/windows-classic-theme { };
  windows98-lxqt-theme = pkgs.callPackage ./pkgs/windows98-lxqt-theme { };
  nixpkgs-search = pkgs.callPackage ./pkgs/nixpkgs-search { };
  opencode-v2 = pkgs.callPackage ./pkgs/opencode-v2 { };
  provenance = pkgs.callPackage ./pkgs/provenance { };
  rc2 = pkgs.callPackage ./pkgs/rc2 { };
  rcsh-language-server = pkgs.callPackage ./pkgs/rcsh-language-server { };
  rea = pkgs.callPackage ./pkgs/rea { };
  rust-glancer = pkgs.callPackage ./pkgs/rust-glancer { };
  tree-sitter-mk = pkgs.callPackage ./pkgs/tree-sitter-mk { };
  tree-sitter-rcsh = pkgs.callPackage ./pkgs/tree-sitter-rcsh { };
  tranquil-pds = pkgs.callPackage ./pkgs/tranquil-pds { upstream = tranquil-pds; };
}
// pkgs.lib.optionalAttrs (gufo != null) {
  inherit gufo;
}
// pkgs.lib.optionalAttrs (gufo-sdk != null) {
  inherit gufo-sdk;
}
