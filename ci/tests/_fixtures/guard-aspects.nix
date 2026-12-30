# Fixtures for `tests/guard-aspects.nix` and its message cells: registries the aspect type built, with
# guard aspects and fragment carriers at aspect positions, and two sources that claim one name.
{
  genLink,
  genMerge,
  aspects,
  mkAspectRegistry,
}:
let
  inherit
    (import ./link.nix {
      inherit
        genLink
        genMerge
        aspects
        mkAspectRegistry
        ;
    })
    srcOf
    provider
    guard
    ;

  hole = {
    nixos = { };
    dbreq.requires = [ "read" ];
  };

  # A requirer at origin `me` beside a provider at `them`. `modules` are functions of the merged
  # registry, so one can name an aspect of another by value.
  keySemantics = (srcOf [ "them" ] provider).keySemantics;
  meOf = modules: {
    registry =
      (mkAspectRegistry {
        inherit keySemantics;
        modules = map (
          tree:
          { config, ... }:
          {
            config.aspects = tree config.aspects;
          }
        ) modules;
      }).config.aspects;
    inherit keySemantics;
    origin = [ "me" ];
  };
  linkMe =
    modules:
    genLink.link { } [
      (srcOf [ "them" ] provider)
      (meOf modules)
    ];
  one = tree: linkMe [ (_: tree) ];

  wholeRows = result: builtins.filter (row: row.kind == "guardAspect") result.manifest;
  row = mixed: from: {
    kind = "guardAspect";
    inherit from mixed;
    fromKind = "aspect";
  };

  # A source built with a declared namespace: its aspects mint under `prefix`, and their names do not
  # show it.
  prefixed =
    prefix: tree:
    (genMerge.evalModuleTree { } [
      {
        options.aspects = (aspects.mkAspectSchema { }).mkAspectOption { providerPrefix = prefix; };
      }
      { aspects = tree; }
    ]).config.aspects;
  named = prefix: description: prefixed prefix { b = { inherit description; }; };
  left = named [ ] "left";
  foreign = named [ "base" ] "foreign";
  unmarked = named [ ] "unmarked";
  # A guard at the same path, in a source under the namespace `prefix`.
  guardedUnder = prefix: prefixed prefix { b = guard { nixos = { }; }; };

  asSource = registry: {
    inherit registry;
    keySemantics = { };
    origin = [ "left" ];
  };

  # One `role` including one aspect, built to be placed a second time.
  local = prefixed [ ] {
    role.includes = [ "b" ];
    b.description = "B";
  };
in
{
  inherit
    hole
    meOf
    linkMe
    one
    wholeRows
    row
    prefixed
    left
    foreign
    unmarked
    guardedUnder
    asSource
    local
    guard
    srcOf
    provider
    ;

  clashRefusal =
    door: key: first: second:
    "gen-link.${door}: two different aspects are named '${key}', at registry positions `${first}` and `${second}`, and a name holds one aspect. Give each its own name, or link them as separate sources, each with its own `origin`.";
}
