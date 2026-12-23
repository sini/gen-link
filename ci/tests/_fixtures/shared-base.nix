# The module two contributors both import by path (`ci/tests/origins.nix`).
{
  config.aspects = {
    base = {
      nixos = { };
      dbcap.provides = [ "read" ];
      includes = [ "helper" ];
    };
    helper.nixos = { };
  };
}
