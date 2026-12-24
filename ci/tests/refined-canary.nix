# A right value under a refined contract links. It guards the pair of libraries: a gen-schema whose
# `checkRefinements` judges the base type, under a gen-link that hands it the whole aspect, refuses
# this provider and every other one of a scalar. The cells of `contract.nix` hand `checkRefined` a
# number directly, so they stay green on such a pair.
{
  genLink,
  genMerge,
  genSchema,
  mkAspectRegistry,
  ...
}:
let
  keySemantics.port = {
    category = "facet";
    contract = "refined";
    option = genMerge.mkOption {
      type = genMerge.types.raw;
      default = null;
    };
    refinedType = genSchema.refined genMerge.types.int {
      check = port: port != 22;
      message = "port 22 is taken";
    };
  };
  source = origin: tree: {
    inherit keySemantics;
    origin = [ origin ];
    registry =
      (mkAspectRegistry {
        inherit keySemantics;
        modules = [ { config.aspects = tree; } ];
      }).config.aspects;
  };
  linked = genLink.link { edges."app/wiki".port = "db/postgres"; } [
    (source "db" { postgres.port.value = 5432; })
    (source "app" { wiki.port.requires = [ ]; })
  ];
in
{
  flake.tests.refined-canary.test-a-right-value-links = {
    expr = map (row: { inherit (row) kind to via; }) linked.manifest;
    expected = [
      {
        kind = "hole";
        to = "db/postgres";
        via = "port";
      }
    ];
  };
}
