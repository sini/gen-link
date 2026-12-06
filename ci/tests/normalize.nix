{
  genLink,
  aspects,
  mkAspectRegistry,
  genPrelude,
  ...
}:
let
  # The `@ref:` token test, from its unit file: the library uses it and does not export it.
  unit = import ../../lib/normalize.nix {
    prelude = genPrelude;
    ref = import ../../lib/ref.nix {
      prelude = genPrelude;
      inherit aspects;
    };
  };
  reg = mkAspectRegistry {
    keySemantics.nixos = {
      category = "class";
    };
    modules = [
      (
        { config, ... }:
        {
          config.aspects = {
            helper.nixos = { };
            main = {
              nixos = { };
              includes = [
                config.aspects.helper # by-value
                (aspects.keyRef "y/apps/media/pg") # by-key
              ];
            };
          };
        }
      )
    ];
  };
  norm = genLink.normalize reg.config.aspects;
  keys = builtins.sort builtins.lessThan (builtins.attrNames norm.nodesByKey);
in
{
  flake.tests.normalize.test-nodes-enumerated = {
    expr = keys;
    expected = [
      "helper"
      "main"
    ];
  };
  flake.tests.normalize.test-byvalue-edge = {
    expr = builtins.any (e: e.from == "main" && e.to == "helper") norm.edges;
    expected = true;
  };
  flake.tests.normalize.test-bykey-edge-tokenized = {
    expr = builtins.any (e: e.from == "main" && unit.hasRefPrefix e.to) norm.edges;
    expected = true;
  };
  flake.tests.normalize.test-refbytoken-records-origin = {
    expr =
      let
        tok = builtins.head (builtins.filter unit.hasRefPrefix (map (e: e.to) norm.edges));
      in
      norm.refByToken.${tok}.origin;
    expected = [ "y" ];
  };
}
