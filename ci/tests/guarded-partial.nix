# GUARDED INCLUDES AND `partial = { known; because; }`.
#
# When an aspect carries an undecided `guard` in `includes`, `resolved.<id>` fails closed by name
# (unless the aspect's own local `provides` strictly shadows imports) instead of silently omitting a
# guard-only aspect or presenting a definite sibling provider as final. `partial = { known; because; }`
# exposes the independently established graph, pre-uniqueness `candidates`, settled `resolved` entries,
# and the ordered guard rows (`because`), without forcing any guard condition or body.
{
  genLink,
  genMerge,
  aspects,
  mkAspectRegistry,
  ...
}:
let
  facetOpt = genMerge.mkOption {
    type = genMerge.types.raw;
    default = null;
  };
  ks = {
    nixos = {
      category = "class";
    };
    dbcap = {
      category = "facet";
      contract = "capability";
      option = facetOpt;
    };
    dbreq = {
      category = "facet";
      contract = "capability";
      option = facetOpt;
    };
  };
  mkSrc = origin: aspectDefs: {
    registry =
      (mkAspectRegistry {
        keySemantics = ks;
        modules = [ { config.aspects = aspectDefs; } ];
      }).config.aspects;
    keySemantics = ks;
    inherit origin;
  };
  guard = aspects.guard (aspects.pred.has "host");
  refused = expr: !(builtins.tryEval (builtins.deepSeq expr expr)).success;

  coreSrc = mkSrc [ "core" ] {
    db.dbcap.provides = [ "read" ];
    fallback.dbcap.provides = [ "fallback" ];
    alt.dbcap.provides = [ "alt" ];
    empty.nixos = { };
  };
in
{
  flake.tests.guarded-partial = {
    test-unguarded-federation-serves-exact-with-empty-because = {
      expr =
        let
          linked = genLink.link { } [
            coreSrc
            (mkSrc [ ] {
              app.includes = [ (aspects.keyRef "core/db") ];
            })
          ];
        in
        {
          exact = linked.resolved."self/app";
          because = linked.partial.because;
          knownResolved = linked.partial.known.resolved."self/app";
          knownCandidates = linked.partial.known.candidates."self/app";
          knownEdges = map (e: "${e.from} -> ${e.to}") linked.partial.known.graph.edges;
        };
      expected = {
        exact = [ "read" ];
        because = [ ];
        knownResolved = [ "read" ];
        knownCandidates = [
          {
            node = "core/db";
            value = [ "read" ];
          }
        ];
        knownEdges = [ "self/app -> core/db" ];
      };
    };

    test-guard-only-aspect-is-present-in-resolved-refuses-exact-and-has-empty-candidates = {
      expr =
        let
          linked = genLink.link { } [
            coreSrc
            (mkSrc [ ] {
              app.includes = [ (guard { includes = [ (aspects.keyRef "nowhere/missing") ]; }) ];
            })
          ];
        in
        {
          presentInResolved = linked.resolved ? "self/app";
          exactRefused = refused linked.resolved."self/app";
          knownResolvedRefused = refused linked.partial.known.resolved."self/app";
          knownCandidates = linked.partial.known.candidates."self/app";
          knownEdges = linked.partial.known.graph.edges;
          because = linked.partial.because;
        };
      expected = {
        presentInResolved = true;
        exactRefused = true;
        knownResolvedRefused = true;
        knownCandidates = [ ];
        knownEdges = [ ];
        because = [
          {
            kind = "guard";
            from = "self/app";
            fromKind = "aspect";
            position = 0;
          }
        ];
      };
    };

    test-guard-with-definite-sibling-refuses-exact-and-exposes-candidate-not-final = {
      expr =
        let
          linked = genLink.link { } [
            coreSrc
            (mkSrc [ ] {
              app.includes = [
                (aspects.keyRef "core/fallback")
                (guard { includes = [ (aspects.keyRef "core/db") ]; })
              ];
            })
          ];
        in
        {
          exactRefused = refused linked.resolved."self/app";
          knownResolvedRefused = refused linked.partial.known.resolved."self/app";
          knownCandidates = linked.partial.known.candidates."self/app";
          knownEdges = map (e: "${e.from} -> ${e.to}") linked.partial.known.graph.edges;
          because = linked.partial.because;
        };
      expected = {
        exactRefused = true;
        knownResolvedRefused = true;
        knownCandidates = [
          {
            node = "core/fallback";
            value = [ "fallback" ];
          }
        ];
        knownEdges = [ "self/app -> core/fallback" ];
        because = [
          {
            kind = "guard";
            from = "self/app";
            fromKind = "aspect";
            position = 1;
          }
        ];
      };
    };

    test-guard-with-two-definite-siblings-exposes-both-candidates-pre-uniqueness = {
      expr =
        let
          linked = genLink.link { } [
            coreSrc
            (mkSrc [ ] {
              app.includes = [
                (aspects.keyRef "core/fallback")
                (aspects.keyRef "core/alt")
                (guard { includes = [ (aspects.keyRef "core/db") ]; })
              ];
            })
          ];
        in
        {
          exactRefused = refused linked.resolved."self/app";
          knownResolvedRefused = refused linked.partial.known.resolved."self/app";
          knownCandidates = linked.partial.known.candidates."self/app";
          because = linked.partial.because;
        };
      expected = {
        exactRefused = true;
        knownResolvedRefused = true;
        knownCandidates = [
          {
            node = "core/fallback";
            value = [ "fallback" ];
          }
          {
            node = "core/alt";
            value = [ "alt" ];
          }
        ];
        because = [
          {
            kind = "guard";
            from = "self/app";
            fromKind = "aspect";
            position = 2;
          }
        ];
      };
    };

    test-local-shadowing-settles-guarded-aspect-exact = {
      expr =
        let
          linked = genLink.link { } [
            coreSrc
            (mkSrc [ ] {
              app = {
                dbcap.provides = [ "local" ];
                includes = [
                  (aspects.keyRef "core/fallback")
                  (guard { includes = [ (aspects.keyRef "core/db") ]; })
                ];
              };
            })
          ];
        in
        {
          exact = linked.resolved."self/app";
          knownResolved = linked.partial.known.resolved."self/app";
          knownCandidates = linked.partial.known.candidates."self/app";
          because = linked.partial.because;
        };
      expected = {
        exact = [ "local" ];
        knownResolved = [ "local" ];
        knownCandidates = [
          {
            node = "self/app";
            value = [ "local" ];
          }
          {
            node = "core/fallback";
            value = [ "fallback" ];
          }
        ];
        because = [
          {
            kind = "guard";
            from = "self/app";
            fromKind = "aspect";
            position = 1;
          }
        ];
      };
    };

    test-unrelated-sibling-and-guard-aspect-leave-settled-aspect-exact = {
      expr =
        let
          linked = genLink.link { } [
            coreSrc
            (mkSrc [ ] {
              clean.includes = [ (aspects.keyRef "core/db") ];
              guarded.includes = [
                (aspects.keyRef "core/fallback")
                (guard { })
              ];
              web = guard { nixos = { }; };
            })
          ];
        in
        {
          cleanExact = linked.resolved."self/clean";
          cleanKnownResolved = linked.partial.known.resolved."self/clean";
          guardedExactRefused = refused linked.resolved."self/guarded";
          guardedCandidates = linked.partial.known.candidates."self/guarded";
          because = linked.partial.because;
        };
      expected = {
        cleanExact = [ "read" ];
        cleanKnownResolved = [ "read" ];
        guardedExactRefused = true;
        guardedCandidates = [
          {
            node = "core/fallback";
            value = [ "fallback" ];
          }
        ];
        because = [
          {
            kind = "guard";
            from = "self/guarded";
            fromKind = "aspect";
            position = 1;
          }
          {
            kind = "guardAspect";
            from = "self/web";
            fromKind = "aspect";
            mixed = false;
          }
        ];
      };
    };

    test-partial-and-refusal-never-force-throwing-guard-condition-or-body = {
      expr =
        let
          rawGuard = {
            __guard = true;
            condition = throw "guard condition forced";
            body = throw "guard body forced";
          };
          baseReg =
            (mkSrc [ ] {
              app.includes = [ (aspects.keyRef "core/fallback") ];
            }).registry;
          linked = genLink.link { } [
            coreSrc
            {
              registry = baseReg // {
                # Hand-appended after `mkAspectRegistry` because the aspect type itself checks guard bodies.
                app = baseReg.app // {
                  includes = baseReg.app.includes ++ [ rawGuard ];
                };
                whole = rawGuard // {
                  name = "whole";
                  meta.loc = [ "whole" ];
                };
              };
              keySemantics = ks;
              origin = [ ];
            }
          ];
        in
        {
          conditionThrows = refused rawGuard.condition;
          bodyThrows = refused rawGuard.body;
          exactRefused = refused linked.resolved."self/app";
          knownResolvedRefused = refused linked.partial.known.resolved."self/app";
          knownCandidates = linked.partial.known.candidates."self/app";
          because = linked.partial.because;
        };
      expected = {
        conditionThrows = true;
        bodyThrows = true;
        exactRefused = true;
        knownResolvedRefused = true;
        knownCandidates = [
          {
            node = "core/fallback";
            value = [ "fallback" ];
          }
        ];
        because = [
          {
            kind = "guard";
            from = "self/app";
            fromKind = "aspect";
            position = 1;
          }
          {
            kind = "guardAspect";
            from = "self/whole";
            fromKind = "aspect";
            mixed = false;
          }
        ];
      };
    };

    test-unwired-hole-guard-still-fires-through-partial = {
      expr =
        let
          linked = genLink.link { } [
            (mkSrc [ ] {
              api.dbreq.requires = [ "read" ];
              web = guard { nixos = { }; };
            })
          ];
        in
        refused linked.partial;
      expected = true;
    };
  };
}
