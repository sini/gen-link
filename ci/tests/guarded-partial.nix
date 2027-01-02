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
  # One source from several modules, each defining aspects.
  mkSrcs = origin: defs: {
    registry =
      (mkAspectRegistry {
        keySemantics = ks;
        modules = map (aspectDefs: { config.aspects = aspectDefs; }) defs;
      }).config.aspects;
    keySemantics = ks;
    inherit origin;
  };
  mkSrc = origin: aspectDefs: mkSrcs origin [ aspectDefs ];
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
                (guard { includes = [ (aspects.keyRef "core/db") ]; })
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

    test-guard-aspect-writing-capability-refuses-exact-and-exposes-sibling-candidate = {
      expr =
        let
          srcCore = mkSrc [ "core" ] {
            fallback.dbcap.provides = [ "fallback" ];
            web = guard { dbcap.provides = [ "web" ]; };
          };
          linked = genLink.link { } [
            srcCore
            (mkSrc [ ] {
              app.includes = [
                (aspects.keyRef "core/fallback")
                (aspects.keyRef "core/web")
              ];
            })
          ];
        in
        {
          appExactRefused = refused linked.resolved."self/app";
          appKnownResolvedRefused = refused linked.partial.known.resolved."self/app";
          appCandidates = linked.partial.known.candidates."self/app";
          webPresent = linked.resolved ? "core/web";
          webExactRefused = refused linked.resolved."core/web";
          because = linked.partial.because;
        };
      expected = {
        appExactRefused = true;
        appKnownResolvedRefused = true;
        appCandidates = [
          {
            node = "core/fallback";
            value = [ "fallback" ];
          }
        ];
        webPresent = true;
        webExactRefused = true;
        because = [
          {
            kind = "guardAspect";
            from = "core/web";
            fromKind = "aspect";
            mixed = false;
          }
        ];
      };
    };

    test-mixed-provider-with-guarded-capability-refuses-exact-not-null = {
      expr =
        let
          mergingFacetOpt = genMerge.mkOption {
            type = genMerge.types.nullOr (genMerge.types.attrsOf (genMerge.types.listOf genMerge.types.str));
            default = null;
          };
          ksMerge = {
            nixos = {
              category = "class";
            };
            dbcap = {
              category = "facet";
              contract = "capability";
              option = mergingFacetOpt;
            };
          };
          mkMergeSrc = origin: modules: {
            registry =
              (mkAspectRegistry {
                keySemantics = ksMerge;
                inherit modules;
              }).config.aspects;
            keySemantics = ksMerge;
            inherit origin;
          };
          linked = genLink.link { } [
            (mkMergeSrc
              [ "core" ]
              [
                { config.aspects.db.dbcap.provides = [ "db1" ]; }
                { config.aspects.db = guard { dbcap.provides = [ "db2" ]; }; }
              ]
            )
            (mkMergeSrc
              [ ]
              [
                { config.aspects.app.includes = [ (aspects.keyRef "core/db") ]; }
              ]
            )
          ];
        in
        {
          appExactRefused = refused linked.resolved."self/app";
          appKnownResolvedRefused = refused linked.partial.known.resolved."self/app";
          dbExactRefused = refused linked.resolved."core/db";
          because = linked.partial.because;
        };
      expected = {
        appExactRefused = true;
        appKnownResolvedRefused = true;
        dbExactRefused = true;
        because = [
          {
            kind = "guardAspect";
            from = "core/db";
            fromKind = "aspect";
            mixed = true;
          }
        ];
      };
    };

    test-mixed-provider-with-non-capability-guard-serves-plain-provides-db2 = {
      expr =
        let
          mkMulti = origin: modules: {
            registry =
              (mkAspectRegistry {
                keySemantics = ks;
                inherit modules;
              }).config.aspects;
            keySemantics = ks;
            inherit origin;
          };
          linked = genLink.link { } [
            (mkMulti
              [ "core" ]
              [
                {
                  config.aspects = {
                    fallback.dbcap.provides = [ "fallback" ];
                    db2.dbcap.provides = [ "db2" ];
                  };
                }
                {
                  config.aspects.db2 = guard {
                    nixos.cfg = throw "db2 guarded body value must stay unread";
                  };
                }
              ]
            )
            (mkMulti
              [ ]
              [
                {
                  config.aspects = {
                    app.includes = [ (aspects.keyRef "core/db2") ];
                    both.includes = [
                      (aspects.keyRef "core/fallback")
                      (aspects.keyRef "core/db2")
                    ];
                  };
                }
              ]
            )
          ];
        in
        {
          appExact = linked.resolved."self/app";
          appKnownResolved = linked.partial.known.resolved."self/app";
          appCandidates = linked.partial.known.candidates."self/app";
          db2Exact = linked.resolved."core/db2";
          bothAmbiguous = refused linked.resolved."self/both";
          bothCandidates = linked.partial.known.candidates."self/both";
          because = linked.partial.because;
        };
      expected = {
        appExact = [ "db2" ];
        appKnownResolved = [ "db2" ];
        appCandidates = [
          {
            node = "core/db2";
            value = [ "db2" ];
          }
        ];
        db2Exact = [ "db2" ];
        bothAmbiguous = true;
        bothCandidates = [
          {
            node = "core/fallback";
            value = [ "fallback" ];
          }
          {
            node = "core/db2";
            value = [ "db2" ];
          }
        ];
        because = [
          {
            kind = "guardAspect";
            from = "core/db2";
            fromKind = "aspect";
            mixed = true;
          }
        ];
      };
    };

    test-include-nested-under-guard-aspect-refuses-when-segment-written-or-mixed = {
      expr =
        let
          mkMulti = origin: modules: {
            registry =
              (mkAspectRegistry {
                keySemantics = ks;
                inherit modules;
              }).config.aspects;
            keySemantics = ks;
            inherit origin;
          };
          linkedWritesSub = genLink.link { } [
            (mkMulti
              [ "core" ]
              [
                {
                  config.aspects = {
                    fallback.dbcap.provides = [ "fallback" ];
                    web = guard { sub.dbcap.provides = [ "s" ]; };
                  };
                }
              ]
            )
            (mkMulti
              [ ]
              [
                {
                  config.aspects.app.includes = [
                    (aspects.keyRef "core/fallback")
                    (aspects.keyRef "core/web/sub")
                  ];
                }
              ]
            )
          ];
          linkedNixosOnly = genLink.link { } [
            (mkMulti
              [ "core" ]
              [
                {
                  config.aspects = {
                    fallback.dbcap.provides = [ "fallback" ];
                    web = guard { nixos = { }; };
                  };
                }
              ]
            )
            (mkMulti
              [ ]
              [
                {
                  config.aspects.app.includes = [
                    (aspects.keyRef "core/fallback")
                    (aspects.keyRef "core/web/sub")
                  ];
                }
              ]
            )
          ];
          linkedMixedSub = genLink.link { } [
            (mkMulti
              [ "core" ]
              [
                { config.aspects.web.sub.dbcap.provides = [ "s" ]; }
                { config.aspects.web = guard { nixos = { }; }; }
              ]
            )
            (mkMulti
              [ ]
              [
                { config.aspects.app.includes = [ (aspects.keyRef "core/web/sub") ]; }
              ]
            )
          ];
        in
        {
          writesSubRefused = refused linkedWritesSub.resolved."self/app";
          nixosOnlyExact = linkedNixosOnly.resolved."self/app";
          mixedSubRefused = refused linkedMixedSub.resolved."self/app";
        };
      expected = {
        writesSubRefused = true;
        nixosOnlyExact = [ "fallback" ];
        mixedSubRefused = true;
      };
    };

    test-mixed-aspect-present-in-resolved-and-candidates = {
      expr =
        let
          mkMulti = origin: modules: {
            registry =
              (mkAspectRegistry {
                keySemantics = ks;
                inherit modules;
              }).config.aspects;
            keySemantics = ks;
            inherit origin;
          };
          linked = genLink.link { } [
            coreSrc
            (mkMulti
              [ ]
              [
                {
                  config.aspects = {
                    mxUnsettled.includes = [ (aspects.keyRef "core/fallback") ];
                    mxSettled.includes = [ (aspects.keyRef "core/fallback") ];
                    mxLocal = {
                      dbcap.provides = [ "local" ];
                      includes = [ (aspects.keyRef "core/fallback") ];
                    };
                  };
                }
                {
                  config.aspects = {
                    mxUnsettled = guard { includes = [ (aspects.keyRef "core/db") ]; };
                    mxSettled = guard { nixos.cfg = throw "mxSettled guarded value must stay unread"; };
                    mxLocal = guard { includes = [ (aspects.keyRef "core/db") ]; };
                  };
                }
              ]
            )
          ];
        in
        {
          unsettledPresentInResolved = linked.resolved ? "self/mxUnsettled";
          unsettledPresentInCandidates = linked.partial.known.candidates ? "self/mxUnsettled";
          unsettledExactRefused = refused linked.resolved."self/mxUnsettled";
          unsettledKnownResolvedRefused = refused linked.partial.known.resolved."self/mxUnsettled";
          unsettledCandidates = linked.partial.known.candidates."self/mxUnsettled";
          settledPresentInResolved = linked.resolved ? "self/mxSettled";
          settledExact = linked.resolved."self/mxSettled";
          settledKnownResolved = linked.partial.known.resolved."self/mxSettled";
          settledCandidates = linked.partial.known.candidates."self/mxSettled";
          localExact = linked.resolved."self/mxLocal";
        };
      expected = {
        unsettledPresentInResolved = true;
        unsettledPresentInCandidates = true;
        unsettledExactRefused = true;
        unsettledKnownResolvedRefused = true;
        unsettledCandidates = [
          {
            node = "core/fallback";
            value = [ "fallback" ];
          }
        ];
        settledPresentInResolved = true;
        settledExact = [ "fallback" ];
        settledKnownResolved = [ "fallback" ];
        settledCandidates = [
          {
            node = "core/fallback";
            value = [ "fallback" ];
          }
        ];
        localExact = [ "local" ];
      };
    };

    test-candidates-do-not-reach-providers-two-steps-away = {
      expr =
        let
          srcCore = mkSrc [ "core" ] {
            db.dbcap.provides = [ "read" ];
            fallback.dbcap.provides = [ "fallback" ];
            mid.includes = [ (aspects.keyRef "core/db") ];
          };
          linked = genLink.link { } [
            srcCore
            (mkSrc [ ] {
              appTwoHops.includes = [
                (aspects.keyRef "core/mid")
                (guard { includes = [ (aspects.keyRef "core/fallback") ]; })
              ];
              appOneHop.includes = [
                (aspects.keyRef "core/fallback")
                (aspects.keyRef "core/mid")
                (guard { includes = [ (aspects.keyRef "core/db") ]; })
              ];
            })
          ];
        in
        {
          twoHopsCandidates = linked.partial.known.candidates."self/appTwoHops";
          oneHopCandidates = linked.partial.known.candidates."self/appOneHop";
        };
      expected = {
        twoHopsCandidates = [ ];
        oneHopCandidates = [
          {
            node = "core/fallback";
            value = [ "fallback" ];
          }
        ];
      };
    };

    test-guard-scan-covers-multiple-nodes-and-later-sources = {
      expr =
        let
          linked = genLink.link { } [
            # First source has NO guards at all.
            coreSrc
            # Second source has THREE guarded aspects (including one guard-only with no definite includes).
            (mkSrc [ ] {
              a.includes = [
                (aspects.keyRef "core/fallback")
                (guard { includes = [ (aspects.keyRef "core/db") ]; })
              ];
              b.includes = [
                (aspects.keyRef "core/alt")
                (guard { dbcap.provides = [ "b-extra" ]; })
              ];
              zGuardOnly.includes = [ (guard { includes = [ (aspects.keyRef "core/db") ]; }) ];
            })
            # Third source has another guard-only aspect.
            (mkSrc [ "extra" ] {
              c.includes = [ (guard { includes = [ (aspects.keyRef "core/db") ]; }) ];
            })
          ];
        in
        {
          aRefused = refused linked.resolved."self/a";
          bRefused = refused linked.resolved."self/b";
          cRefused = refused linked.resolved."extra/c";
          zPresent = linked.resolved ? "self/zGuardOnly";
          zRefused = refused linked.resolved."self/zGuardOnly";
          aKnownRefused = refused linked.partial.known.resolved."self/a";
          bKnownRefused = refused linked.partial.known.resolved."self/b";
          cKnownRefused = refused linked.partial.known.resolved."extra/c";
          zKnownRefused = refused linked.partial.known.resolved."self/zGuardOnly";
          becauseFroms = map (r: r.from) linked.partial.because;
        };
      expected = {
        aRefused = true;
        bRefused = true;
        cRefused = true;
        zPresent = true;
        zRefused = true;
        aKnownRefused = true;
        bKnownRefused = true;
        cKnownRefused = true;
        zKnownRefused = true;
        becauseFroms = [
          "extra/c"
          "self/a"
          "self/b"
          "self/zGuardOnly"
        ];
      };
    };

    test-guarded-body-writing-neither-key-settles-without-forcing-values-while-unreadable-stays-unsettled = {
      expr =
        let
          rawFnGuard = {
            __guard = true;
            condition = throw "fn guard condition must stay unread";
            body = x: x;
          };
          rawThrowGuard = {
            __guard = true;
            condition = throw "throw guard condition must stay unread";
            body = throw "throw guard body";
          };
          rawPlainNixosGuard = {
            __guard = true;
            condition = throw "raw plain guard condition must stay unread";
            body = {
              nixos = throw "raw plain guard top-level field value must stay unread";
            };
          };
          baseReg =
            (mkSrc [ ] {
              settledInline.includes = [
                (aspects.keyRef "core/fallback")
                (guard { nixos.cfg = throw "inline nixos value must stay unread"; })
              ];
              settledRawPlain.includes = [ (aspects.keyRef "core/fallback") ];
              settledEmpty.includes = [
                (aspects.keyRef "core/fallback")
                (guard { })
              ];
              settledGuardAspectTarget.includes = [
                (aspects.keyRef "core/fallback")
                (aspects.keyRef "core/web")
              ];
              unsettledKeyRef.includes = [
                (aspects.keyRef "core/fallback")
                (guard (aspects.keyRef "core/db"))
              ];
              settledCollapsedMkIf.includes = [
                (aspects.keyRef "core/fallback")
                (guard (genMerge.mkIf true { nixos = { }; }))
              ];
              unsettledCollapsedMkIfCap.includes = [
                (aspects.keyRef "core/fallback")
                (guard (genMerge.mkIf true { dbcap.provides = [ "x" ]; }))
              ];
              unsettledStringRef.includes = [
                (aspects.keyRef "core/fallback")
                (guard "settledInline")
              ];
              unsettledFn.includes = [ (aspects.keyRef "core/fallback") ];
              unsettledThrow.includes = [ (aspects.keyRef "core/fallback") ];
            }).registry;
          linked = genLink.link { } [
            (mkSrc [ "core" ] {
              fallback.dbcap.provides = [ "fallback" ];
              db.dbcap.provides = [ "read" ];
              web = guard { nixos.cfg = throw "web nixos value must stay unread"; };
            })
            {
              registry = baseReg // {
                settledRawPlain = baseReg.settledRawPlain // {
                  includes = baseReg.settledRawPlain.includes ++ [ rawPlainNixosGuard ];
                };
                unsettledFn = baseReg.unsettledFn // {
                  includes = baseReg.unsettledFn.includes ++ [ rawFnGuard ];
                };
                unsettledThrow = baseReg.unsettledThrow // {
                  includes = baseReg.unsettledThrow.includes ++ [ rawThrowGuard ];
                };
              };
              keySemantics = ks;
              origin = [ ];
            }
          ];
        in
        {
          settledInline = linked.resolved."self/settledInline";
          settledRawPlain = linked.resolved."self/settledRawPlain";
          settledEmpty = linked.resolved."self/settledEmpty";
          settledCollapsedMkIf = linked.resolved."self/settledCollapsedMkIf";
          settledGuardAspectTarget = linked.resolved."self/settledGuardAspectTarget";
          unsettledKeyRefRefused = refused linked.resolved."self/unsettledKeyRef";
          unsettledCollapsedMkIfCapRefused = refused linked.resolved."self/unsettledCollapsedMkIfCap";
          unsettledStringRefRefused = refused linked.resolved."self/unsettledStringRef";
          unsettledFnRefused = refused linked.resolved."self/unsettledFn";
          unsettledThrowRefused = refused linked.resolved."self/unsettledThrow";
        };
      expected = {
        settledInline = [ "fallback" ];
        settledRawPlain = [ "fallback" ];
        settledEmpty = [ "fallback" ];
        settledCollapsedMkIf = [ "fallback" ];
        settledGuardAspectTarget = [ "fallback" ];
        unsettledKeyRefRefused = true;
        unsettledCollapsedMkIfCapRefused = true;
        unsettledStringRefRefused = true;
        unsettledFnRefused = true;
        unsettledThrowRefused = true;
      };
    };

    # The plain definition of a mixed aspect includes a local aspect by its bare name and a registered
    # one by its value: each is an identifier the walk can step to, as it is with no guard beside it.
    test-mixed-aspect-plain-includes-by-name-and-by-value-serve = {
      expr =
        let
          readApp =
            extra: include:
            let
              linked = genLink.link { } [
                coreSrc
                (mkSrcs [ ] (
                  [
                    {
                      near.dbcap.provides = [ "near" ];
                      app.includes = [ include ];
                    }
                  ]
                  ++ extra
                ))
              ];
            in
            {
              exact = linked.resolved."self/app";
              candidates = map (c: c.node) linked.partial.known.candidates."self/app";
            };
          guarded = readApp [ { app = guard { nixos = { }; }; } ];
          plain = readApp [ ];
        in
        {
          byName = guarded "near";
          byNamePlain = plain "near";
          byValue = guarded coreSrc.registry.db;
          byValuePlain = plain coreSrc.registry.db;
        };
      expected = {
        byName = {
          exact = [ "near" ];
          candidates = [ "self/near" ];
        };
        byNamePlain = {
          exact = [ "near" ];
          candidates = [ "self/near" ];
        };
        byValue = {
          exact = [ "read" ];
          candidates = [ "core/db" ];
        };
        byValuePlain = {
          exact = [ "read" ];
          candidates = [ "core/db" ];
        };
      };
    };

    # A guard written in the plain `includes` of a mixed aspect is judged as one in a node's is.
    test-mixed-aspect-plain-includes-holding-a-guard-is-judged-by-its-body = {
      expr =
        let
          linkedWith =
            body:
            genLink.link { } [
              coreSrc
              (mkSrcs
                [ ]
                [
                  {
                    app.includes = [
                      (aspects.keyRef "core/fallback")
                      (guard body)
                    ];
                  }
                  { app = guard { nixos = { }; }; }
                ]
              )
            ];
          classOnly = linkedWith { nixos = { }; };
          writesCap = linkedWith { dbcap.provides = [ "late" ]; };
        in
        {
          classOnly = classOnly.resolved."self/app";
          writesCapRefused = refused writesCap.resolved."self/app";
          writesCapCandidates = map (c: c.node) writesCap.partial.known.candidates."self/app";
        };
      expected = {
        classOnly = [ "fallback" ];
        writesCapRefused = true;
        writesCapCandidates = [ "core/fallback" ];
      };
    };
  };
}
