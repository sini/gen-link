{
  genLink,
  genMerge,
  aspects,
}:
let
  aspectOption = (aspects.mkAspectSchema { }).mkAspectOption;
  tree =
    providerPrefix: declarations:
    (genMerge.evalModuleTree { } [
      { options.aspects = aspectOption { inherit providerPrefix; }; }
      { aspects = declarations; }
    ]).config.aspects;
  local = tree [ ] { b.description = "local"; };
  default = tree [ ] { b.description = "other default"; };
  provider = tree [ "provider" ] { b.description = "provider"; };
  unregistered = tree [ "unregistered" ] { b.description = "unregistered"; };
  source = label: registry: {
    inherit registry;
    origin = [ label ];
    keySemantics = { };
  };
  including = value: (tree [ ] { user.includes = [ value ]; }).user;
  from =
    label: registry: value:
    source label (registry // { user = including value; });
  base = source "base" provider;
  use =
    value:
    genLink.link { } [
      (from "left" local value)
      base
    ];
  target = result: (builtins.head result.graph.edges).to;
in
{
  inherit target;
  local = use local.b;
  equalDefault = use default.b;
  registered = use provider.b;
  missing = use unregistered.b;
  unreadBody = use (provider.b // { includes = throw "unread foreign body"; });
  explicit = use (aspects.keyRef "base/b");
  ambiguous = genLink.link { } [
    (from "left" local provider.b)
    base
    (source "other" provider)
  ];
  localClaim = genLink.link { } [
    ((from "left" provider provider.b) // { alias.b = "local"; })
    base
  ];
  alias = genLink.link { } [
    (from "left" local provider.b)
    (base // { alias.b = "pkg/renamed"; })
  ];
  nested =
    let
      registry = tree [ "p" ] {
        "pkg/b".description = "one segment";
        pkg.b.description = "two segments";
      };
    in
    map
      (
        value:
        target (
          genLink.link { } [
            (from "left" { } value)
            (source "base" registry)
          ]
        )
      )
      [
        registry."pkg/b"
        registry.pkg.b
      ];
  unread =
    let
      result = genLink.link { } [
        (source "left" (
          local
          // {
            user = (including local.b) // {
              includes = throw "unread includes";
            };
          }
        ))
        base
      ];
    in
    builtins.attrNames result.nodes;
  standalone = (genLink.normalize { user = including provider.b; }).edges;
}
