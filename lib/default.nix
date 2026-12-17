{ pkgs }:

with pkgs.lib;
{
  gitHooksModules = import ../git-hooks-modules;
}
