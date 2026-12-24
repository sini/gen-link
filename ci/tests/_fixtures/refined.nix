# One refined edge, `app/wiki#port <- db/postgres`, over a chosen type and provider. Not a suite: the
# tree importer ignores `_fixtures/`.
{
  genLink,
  genMerge,
  genSchema,
  aspects,
  mkAspectRegistry,
}:
rec {
  # The alternative: `raw` takes one definition, or equal ones, and merges nothing.
  rawSlot = genMerge.mkOption {
    type = genMerge.types.raw;
    default = null;
  };
  # The documented slot type, which merges two modules' fields and priorities. Its `raw` arm hands a bare value or a
  # function to `link`, which says what to write instead.
  slot = genMerge.mkOption {
    type = with genMerge.types; nullOr (either (lazyAttrsOf raw) raw);
    default = null;
  };
  # The same without the `raw` arm. The documented type must answer as this one wherever every definition is a set.
  mergingOnly = genMerge.mkOption {
    type = with genMerge.types; nullOr (lazyAttrsOf raw);
    default = null;
  };
  capability = {
    category = "facet";
    contract = "capability";
    option = slot;
  };
  refinedFacet = refinedType: {
    category = "facet";
    contract = "refined";
    option = slot;
    inherit refinedType;
  };
  vocabulary = type: {
    nixos.category = "class";
    port = refinedFacet type;
    dbcap = capability;
  };
  refined =
    base: check:
    genSchema.refined base {
      inherit check;
      message = "bad port";
    };

  # `modules`: each is the `config.aspects` of one module.
  sourceOf = origin: keySemantics: modules: {
    inherit keySemantics;
    origin = [ origin ];
    registry =
      (mkAspectRegistry {
        inherit keySemantics;
        modules = map (tree: { config.aspects = tree; }) modules;
      }).config.aspects;
  };

  # `provider` is the body of `db/postgres`, `hole` the slot of `app/wiki`.
  edge =
    {
      type,
      provider,
      hole ? {
        requires = [ ];
      },
      dbVocabulary ? vocabulary type,
      others ? { },
      filler ? "db/postgres",
    }:
    genLink.link { edges."app/wiki".port = filler; } [
      (sourceOf "db" dbVocabulary [ ({ postgres = provider; } // others) ])
      (sourceOf "app" (vocabulary type) [ { wiki.port = hole; } ])
    ];
  valued =
    type: value:
    edge {
      inherit type;
      provider.port = { inherit value; };
    };
  # `db/postgres` declares nothing itself; each of `definitions` is one module's definition of its slot.
  written =
    type: option: definitions:
    let
      keySemantics = vocabulary type // {
        port = refinedFacet type // {
          inherit option;
        };
      };
    in
    genLink.link { edges."app/wiki".port = "db/postgres"; } [
      (sourceOf "db" keySemantics (
        [ { postgres = { }; } ] ++ map (port: { postgres = { inherit port; }; }) definitions
      ))
      (sourceOf "app" keySemantics [ { wiki.port.requires = [ ]; } ])
    ];
  twice =
    type: option: x: y:
    written type option [
      x
      y
    ];

  # Every edge is checked when any field of the result is read.
  links = result: (builtins.tryEval (builtins.length result.manifest)).success;
  # Whether an ordinary option of the same type serves the value.
  serves =
    type: value:
    (builtins.tryEval (
      builtins.deepSeq
        (genMerge.evalModuleTree { } [
          {
            options.value = genMerge.mkOption { inherit type; };
            config = { inherit value; };
          }
        ]).config.value
        true
    )).success;

  guard = aspects.guard (aspects.pred.has "host");
}
