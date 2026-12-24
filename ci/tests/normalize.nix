{
  genLink,
  aspects,
  mkAspectRegistry,
  genPrelude,
  genMerge,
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
  fixtures = import ./_fixtures/link.nix {
    inherit
      genLink
      genMerge
      aspects
      mkAspectRegistry
      ;
  };
  edgesRead =
    registry: (builtins.tryEval (builtins.deepSeq (genLink.normalize registry).edges true)).success;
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

  # An entry of no recognised shape adds no edge, so it is refused rather than dropped in silence.
  flake.tests.normalize.test-an-unrecognised-include-is-refused = {
    expr = builtins.mapAttrs (_: include: edgesRead (fixtures.handRegistry include)) {
      number = 42;
      function = x: x;
      keyless.nixos = { };
      path = ./normalize.nix;
      absent = null;
    };
    expected = {
      number = false;
      function = false;
      keyless = false;
      path = false;
      absent = false;
    };
  };
  # The aspect type passes a path and `null` through unchanged, so an ordinary registry can hold them.
  flake.tests.normalize.test-an-unrecognised-include-in-a-typed-registry-is-refused = {
    expr = builtins.mapAttrs (_: include: edgesRead (fixtures.typedRegistry include)) {
      path = ./normalize.nix;
      absent = null;
    };
    expected = {
      path = false;
      absent = false;
    };
  };
  # ★ THE CONTROL, SAME TWO REGISTRIES AND SAME READING: every recognised shape is still accepted.
  flake.tests.normalize.test-control-a-recognised-include-is-accepted = {
    expr =
      builtins.mapAttrs
        (_: include: {
          hand = edgesRead (fixtures.handRegistry include);
          typed = edgesRead (fixtures.typedRegistry include);
        })
        {
          guard = fixtures.guard { };
          reference = aspects.keyRef "y/apps/media/pg";
          name = "user";
          value = reg.config.aspects.helper;
        };
    expected =
      let
        accepted = {
          hand = true;
          typed = true;
        };
      in
      {
        guard = accepted;
        reference = accepted;
        name = accepted;
        value = accepted;
      };
  };
}
