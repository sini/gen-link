# Registries for the unfinished-aspect cells, read by both test outputs.
{
  genLink,
  genMerge,
  aspects,
  mkAspectRegistry,
}:
let
  keySemantics.nixos.category = "class";
  registry = modules: (mkAspectRegistry { inherit keySemantics modules; }).config.aspects;
  source = registry: { inherit registry keySemantics; };
  from = origin: registry: source registry // { origin = [ origin ]; };

  finished = registry [
    {
      config.aspects = {
        web.nixos = { };
        gated = aspects.guard (aspects.pred.eq [ "host" "name" ] "x") { nixos = { }; };
      };
    }
  ];

  # What another constructor finished: an aspect's names and no identity. Every value throws, so a
  # refusal that reads one of them answers with its text and not with the refusal.
  unfinished = {
    name = throw "NAME READ";
    includes = throw "INCLUDES READ";
    nixos = throw "CONTENT READ";
  };

  namespace =
    fields: definitions:
    (genMerge.evalModuleTree { } [
      { options.schema = (aspects.mkAspectSchema { inherit keySemantics; }).schemaOption; }
      ((aspects.mkAspectSchema { inherit keySemantics; }).mkNamespace {
        name = "tools";
        inherit fields;
      })
      definitions
    ]).config.tools;

  # A framework's own field, shared by the namespace, with both names and no identity.
  withField = namespace {
    defaults = genMerge.mkOption {
      type = genMerge.types.raw;
      default = {
        name = "standard";
        includes = [ ];
      };
    };
  } { tools.web.nixos = { }; };

  mine =
    include:
    registry [
      {
        config.aspects.web.description = "mine";
        config.aspects.box.includes = [ include ];
      }
    ];
  theirs = registry [ { config.aspects.web.description = "theirs"; } ];
  edgesOver =
    include:
    map (e: "${e.from} -> ${e.to}")
      (genLink.link { } [
        (source (mine include))
        (from "them" theirs)
      ]).graph.edges;

  refusal =
    door: at: key:
    "${door}: aspect '${key}'${at} has `name` and `includes` and no `id_hash`: gen-aspects did not finish it, and it would be dropped. Build it with gen-aspects (`mkNamespace` or `mkAspectModule`) from the modules that define it, and link that registry; a namespace's `from` refuses the finished set. If '${key}' is not an aspect, leave it out: `removeAttrs registry [ \"${key}\" ]`.";
in
{
  inherit
    source
    from
    finished
    unfinished
    namespace
    withField
    theirs
    edgesOver
    refusal
    ;
}
