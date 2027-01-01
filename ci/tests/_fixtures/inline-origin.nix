{
  genLink,
  genMerge,
  aspects,
}:
let
  keySemantics.nixos.category = "class";
  schema = (aspects.mkAspectSchema { inherit keySemantics; }).mkAspectOption;
  tree =
    prefix: modules:
    (genMerge.evalModuleTree { } (
      [
        { options.aspects = schema { providerPrefix = prefix; }; }
      ]
      ++ modules
    )).config.aspects;
  foreign = tree [ "foreign" ] [ { aspects."[x]".description = "foreign"; } ];
  local = { config, ... }: {
    aspects."[x]".description = "local";
    aspects.user.includes = [
      config.aspects."[x]"
      (aspects.keyRef "far/other")
      "[x]"
    ];
  };
  make = modules: tree [ "provider" ] ([ local ] ++ modules);
  link =
    registry:
    genLink.link { } [
      {
        inherit registry keySemantics;
        origin = [ "corpus" ];
      }
      {
        registry = tree [ "far" ] [ { aspects.other.description = "far"; } ];
        inherit keySemantics;
        origin = [ "far" ];
      }
    ];
  project =
    target: result: builtins.filter (edge: edge.from == "corpus/${target}") result.graph.edges;
  missingAspect = foreign."[x]";
  lazyCopy = missingAspect // {
    id_hash = throw "unread by-value stamp";
  };
  scenarios = {
    record = make [ { aspects.body.includes = [ { description = "inline"; } ]; } ];
    function = make [
      { aspects.body = { config, ... }: { includes = [ { description = "inline"; } ]; }; }
    ];
    split = make [
      { aspects.body.description = "split"; }
      { aspects.body = { config, ... }: { nixos.example = "split"; }; }
    ];
    nested = make [ { aspects.body.includes = [ { includes = [ { description = "nested"; } ]; } ]; } ];
    guard = make [
      {
        aspects.body.includes = [
          (aspects.guard aspects.pred.always { includes = [ { description = "guarded"; } ]; })
        ];
      }
    ];
    unregistered = make [ { aspects.body.includes = [ missingAspect ]; } ];
    unreadStamp = make [ { aspects.body.includes = [ lazyCopy ]; } ];
  };
in
{
  inherit scenarios;
  unrelated = builtins.mapAttrs (_: reg: project "user" (link reg)) scenarios;
  inlineEdges = builtins.mapAttrs (_: reg: project "body" (link reg)) scenarios;
  guards = (link scenarios.guard).manifest;
}
