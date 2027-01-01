# A registry entry that something other than gen-aspects finished is refused, and what is lawful
# beside it links as before. The refusal's text is in `../tests-error-unfinished.nix`.
{
  genLink,
  genMerge,
  aspects,
  mkAspectRegistry,
  ...
}:
let
  f = import ./_fixtures/unfinished.nix {
    inherit
      genLink
      genMerge
      aspects
      mkAspectRegistry
      ;
  };
  inherit (f) source from unfinished;
  refused = v: !(builtins.tryEval (builtins.deepSeq v true)).success;
  linked = registry: genLink.link { } [ (source registry) ];
  nodes = registry: builtins.attrNames (linked registry).nodes;
  beside = f.finished // {
    gear = unfinished;
  };
in
{
  flake.tests.unfinished.test-link-refuses-it-whichever-field-is-read = {
    expr = map (field: refused (linked { gear = unfinished; }).${field}) [
      "graph"
      "manifest"
      "nodes"
      "bound"
      "resolved"
    ];
    expected = [
      true
      true
      true
      true
      true
    ];
  };
  flake.tests.unfinished.test-a-mixed-registry-is-refused = {
    expr = refused (genLink.normalize beside).edges;
    expected = true;
  };
  flake.tests.unfinished.test-a-finished-aspect-and-a-guard-aspect-are-unmoved = {
    expr = {
      nodes = nodes f.finished;
      rows = map (row: "${row.kind} ${row.from}") (linked f.finished).manifest;
    };
    expected = {
      nodes = [ "self/web" ];
      rows = [ "guardAspect self/gated" ];
    };
  };
  # Raw definitions and a registry handed one level too high look like lawful values.
  flake.tests.unfinished.test-raw-definitions-and-one-level-too-high-are-not-told-apart = {
    expr = {
      raw = nodes { gear.nixos = { }; };
      besideAnAspect = nodes (f.finished // { gear.nixos = { }; });
      tooHigh = nodes { aspects = f.finished; };
    };
    expected = {
      raw = [ ];
      besideAnAspect = [ "self/web" ];
      tooHigh = [ ];
    };
  };
  flake.tests.unfinished.test-a-namespace-that-shares-only-classes-links = {
    expr = nodes (f.namespace { } { namespace.tools.classes.box.description = "Box"; });
    expected = [ ];
  };
  flake.tests.unfinished.test-only-the-registry-s-own-entries-are-tested = {
    expr = nodes {
      web = f.finished.web // {
        inner = unfinished;
      };
    };
    expected = [ "self/web" ];
  };
  flake.tests.unfinished.test-a-field-left-out-of-the-registry-links = {
    expr = {
      whole = refused (linked f.withField).nodes;
      without = nodes (removeAttrs f.withField [ "defaults" ]);
    };
    expected = {
      whole = true;
      without = [ "self/web" ];
    };
  };
  # An include by value stays with the includer's own aspect of that identity; `keyRef` names the
  # other source's.
  flake.tests.unfinished.test-keyref-reaches-the-other-source-where-a-value-does-not = {
    expr = {
      byValue = f.edgesOver f.theirs.web;
      byKeyRef = f.edgesOver (aspects.keyRef "them/web");
    };
    expected = {
      byValue = [ "self/box -> self/web" ];
      byKeyRef = [ "self/box -> them/web" ];
    };
  };
}
