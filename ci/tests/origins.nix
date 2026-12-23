# ONE ORIGIN NAMES ONE SOURCE: `link` refuses two sources at one origin, `disjointUnion` two subgraphs
# that share an identifier.
#
# The refusals here are booleans; `ci/tests-error.nix` (`origin-sharing-refusals`) pins the texts.
{
  genLink,
  genMerge,
  aspects,
  mkAspectRegistry,
  lib,
  ...
}:
let
  inherit
    (import ./_fixtures/link.nix {
      inherit
        genLink
        genMerge
        aspects
        mkAspectRegistry
        ;
    })
    srcOf
    keySemantics
    ;

  plain.nixos = { };
  prov = tag: plain // { dbcap.provides = [ tag ]; };
  need = tag: plain // { dbreq.requires = [ tag ]; };
  to = r: plain // { includes = [ (aspects.keyRef r) ]; };
  drop = s: removeAttrs s [ "origin" ];
  web = o: srcOf o { web = prov "web"; };
  other = o: srcOf o { other = prov "other"; };
  # Built anew at each call, and its class content is a function, as real ones are.
  top =
    _:
    srcOf [ "top" ] {
      pg = prov "read" // {
        nixos =
          { pkgs, ... }:
          {
            x = 1;
          };
      };
    };
  left = srcOf [ "left" ] { l = to "top/pg"; };
  right = srcOf [ "right" ] { r = to "top/pg"; };
  noPorts = rec {
    origin = [ "x" ];
    keySemantics.nixos.category = "class";
    registry =
      (mkAspectRegistry {
        inherit keySemantics;
        modules = [ { config.aspects.base = plain; } ];
      }).config.aspects;
  };
  dead = o: {
    registry = throw "read";
    keySemantics = throw "read";
    origin = o;
  };

  valueOr =
    refused: v:
    let
      t = builtins.tryEval (builtins.deepSeq v v);
    in
    if t.success then t.value else refused;

  nonEmpty =
    r:
    removeAttrs r (
      builtins.filter (n: r.${n} == [ ] || r.${n} == { } || r.${n} == null) (builtins.attrNames r)
    );
  arrows = map (e: "${e.from} -> ${e.to}");
  nodeView =
    en:
    {
      inherit (en) origin;
    }
    // nonEmpty {
      provides = en.node.dbcap.provides or null;
      requires = en.node.dbreq.requires or null;
    };
  # A field with nothing in it is left out, so a literal shows only what the case is about.
  linkedWith =
    opts: sources:
    let
      r = genLink.link opts sources;
    in
    valueOr "refused" (nonEmpty {
      nodes = builtins.mapAttrs (_: nodeView) r.nodes;
      edges = arrows r.graph.edges;
      manifest = map (
        m: "${m.kind} ${m.from} -> ${m.to}${if m.via == null then "" else " via ${m.via}"}"
      ) r.manifest;
      inherit (r) resolved;
      bound = builtins.listToAttrs (
        map (b: {
          name = b.identifier;
          value = b.relata;
        }) r.bound
      );
    });
  linked = linkedWith { };
  stamp = o: tree: genLink.originStamp { } o (genLink.normalize (srcOf o tree).registry);
  webAt = o: tag: stamp o { web = prov tag; };
  union =
    subgraphs:
    let
      u = genLink.disjointUnion subgraphs;
    in
    valueOr "refused" (nonEmpty {
      nodes = builtins.mapAttrs (_: nodeView) u.idToNode;
      edges = arrows u.graph.edges;
      vertices = builtins.sort builtins.lessThan u.graph.nodes;
    });
  fieldsOf =
    sources:
    let
      r = genLink.link { } sources;
    in
    builtins.mapAttrs (_: v: valueOr "refused" (builtins.seq v "answers")) {
      inherit (r)
        graph
        manifest
        nodes
        bound
        resolved
        ;
    };
  refusedCells = cases: {
    expr = cases;
    expected = builtins.mapAttrs (_: _: "refused") cases;
  };

  # ── Two contributors, one namespace: their MODULES go into one registry, linked once ──
  baseWith =
    extra: nixos:
    {
      config.aspects = {
        base = {
          inherit nixos;
          dbcap.provides = [ "read" ];
          includes = [ "helper" ];
        };
        helper.nixos = { };
      };
    }
    // extra;
  # Separate calls build separate functions, so nothing can count two copies as one by comparing them.
  classFn =
    _:
    { pkgs, ... }:
    {
      x = 1;
    };
  keyed.key = "shared/base";
  mergedWith =
    opts: baseOfWeb: baseOfApp:
    let
      r = genLink.link opts [
        {
          registry =
            (mkAspectRegistry {
              inherit keySemantics;
              modules = [
                {
                  imports = [ baseOfWeb ];
                  config.aspects.web = plain // {
                    includes = [ "base" ];
                  };
                }
                {
                  imports = [ baseOfApp ];
                  config.aspects.app = need "read" // {
                    includes = [ "base" ];
                  };
                }
              ];
            }).config.aspects;
          inherit keySemantics;
          origin = [ "ns" ];
        }
      ];
      base = r.nodes."ns/base".node;
    in
    valueOr "refused" {
      names = builtins.attrNames r.nodes;
      edges = arrows r.graph.edges;
      inherit (base.dbcap) provides;
      classCopies = builtins.length base.nixos.imports;
    };
  merged = mergedWith { edges."ns/app".dbreq = "ns/base"; };
  once = {
    names = [
      "ns/app"
      "ns/base"
      "ns/helper"
      "ns/web"
    ];
    edges = [
      "ns/app -> ns/base"
      "ns/base -> ns/helper"
      "ns/web -> ns/base"
    ];
    provides = [ "read" ];
    classCopies = 1;
  };

  registryOf =
    modules:
    (mkAspectRegistry {
      inherit keySemantics modules;
    }).config.aspects;
  # Two versions of one shared module, with and without a statement of which version it is.
  version =
    v: extra:
    keyed
    // {
      config.aspects.base = prov v;
    }
    // extra;
  says =
    v:
    version v {
      __keyEq = {
        subject.version = v;
        decide = a: b: a == b;
      };
    };
  deeper = m: { imports = [ { imports = [ m ]; } ]; };
  tagOf =
    modules:
    valueOr "refused"
      (genLink.link { } [
        {
          registry = registryOf modules;
          inherit keySemantics;
          origin = [ "ns" ];
        }
      ]).nodes."ns/base".node.dbcap.provides;

  # One list option under each engine, so the two read the very same modules.
  versionList = v: keyed // { config.l = [ v ]; };
  bothEngines = modules: {
    gen =
      (genMerge.evalModuleTree { } (
        [
          {
            options.l = genMerge.mkOption {
              type = genMerge.types.listOf genMerge.types.str;
            };
          }
        ]
        ++ modules
      )).config.l;
    nixpkgs =
      (lib.evalModules {
        modules = [
          {
            options.l = lib.mkOption {
              type = lib.types.listOf lib.types.str;
            };
          }
        ]
        ++ modules;
      }).config.l;
  };

  # Two contributors who share nothing but the aspect name `web`, and no module key.
  unrelated =
    one: two:
    let
      r = genLink.link { } [
        {
          registry = registryOf [
            {
              config.aspects = {
                web = one;
                a.nixos = { };
              };
            }
            {
              config.aspects = {
                web = two;
                b.nixos = { };
              };
            }
          ];
          inherit keySemantics;
          origin = [ "ns" ];
        }
      ];
      inherit (r.nodes."ns/web") node;
    in
    valueOr "refused" {
      names = builtins.attrNames r.nodes;
      edges = builtins.sort builtins.lessThan (arrows r.graph.edges);
      provides = node.dbcap.provides or null;
      classCopies = builtins.length node.nixos.imports;
    };
in
{
  flake.tests.origins = {
    test-two-sources-at-one-origin-are-refused = refusedCells {
      overlapping = linked [
        (srcOf [ "x" ] { web = prov "one"; })
        (srcOf [ "x" ] { web = prov "two"; })
      ];
      parts = linked [
        (srcOf [ "x" ] { a = prov "a"; })
        (srcOf [ "x" ] { b = prov "b"; })
      ];
      partsUnderOneParent = linked [
        (srcOf [ "x" ] { apps.a = prov "a"; })
        (srcOf [ "x" ] { apps.b = prov "b"; })
      ];
      oneReferringToTheOther = linked [
        (srcOf [ "x" ] { a = prov "a"; })
        (srcOf [ "x" ] { b = to "x/a"; })
      ];
      oneSourceListedTwice =
        let
          s = web [ "x" ];
        in
        linked [
          s
          s
        ];
      notNeighbours = linked [
        (web [ "x" ])
        (web [ "y" ])
        (srcOf [ "x" ] { b = prov "b"; })
      ];
    };
    test-what-a-shared-origin-used-to-lose-is-refused = refusedCells {
      requirementReadUnderAnotherVocabulary = linked [
        noPorts
        (srcOf [ "x" ] { app = need "read"; })
      ];
      requirementOverwritten = linked [
        (srcOf [ "x" ] { app = need "read"; })
        (srcOf [ "x" ] { app = plain; })
      ];
      edgeOfALostNode = linked [
        (srcOf [ "p" ] { pg = prov "read"; })
        (srcOf [ "x" ] { app = to "p/pg"; })
        (srcOf [ "x" ] { app = plain; })
      ];
      diamond = linked [
        (top 1)
        left
        (top 2)
        right
      ];
    };
    test-the-importer-is-one-source = refusedCells {
      emptyTwice = linked [
        (web [ ])
        (other [ ])
      ];
      emptyBesideOmitted = linked [
        (web [ ])
        (drop (other [ ]))
      ];
      omittedTwice = linked [
        (drop (web [ ]))
        (drop (other [ ]))
      ];
      emptyBesideSelf = linked [
        (web [ ])
        (other [ "self" ])
      ];
      selfAlone = linked [ (web [ "self" ]) ];
    };
    test-disjoint-union-refuses-a-shared-identifier = refusedCells {
      differentNodes = union [
        (webAt [ "x" ] "one")
        (webAt [ "x" ] "two")
      ];
      oneSubgraphTwice =
        let
          s = webAt [ "x" ] "one";
        in
        union [
          s
          s
        ];
      importerInTwoSpellings = union [
        (webAt [ ] "one")
        (webAt [ "self" ] "two")
      ];
      againstAUnion = union [
        (genLink.disjointUnion [
          (webAt [ "x" ] "a")
          (webAt [ "y" ] "b")
        ])
        (webAt [ "x" ] "c")
      ];
    };
    test-every-field-refuses-a-shared-origin = refusedCells (fieldsOf [
      (web [ "x" ])
      (srcOf [ "x" ] { b = prov "b"; })
    ]);

    test-control-every-field-answers = {
      expr = fieldsOf [
        (web [ "x" ])
        (srcOf [ "y" ] { b = prov "b"; })
      ];
      expected = {
        graph = "answers";
        manifest = "answers";
        nodes = "answers";
        bound = "answers";
        resolved = "answers";
      };
    };
    test-control-distinct-origins-link = {
      expr = {
        distinct = linked [
          (web [ "x" ])
          (web [ "y" ])
        ];
        distinctReversed = linked [
          (web [ "y" ])
          (web [ "x" ])
        ];
        oneSourceAtTwoOrigins =
          let
            s = web [ "x" ];
          in
          linked [
            s
            (s // { origin = [ "y" ]; })
          ];
        oneOriginAPrefixOfAnother = linked [
          (srcOf [ "apps" ] { x.b = prov "1"; })
          (srcOf [ "apps" "x" ] { b = prov "2"; })
        ];
        slashInASegment = linked [
          (web [ "a/b" ])
          (web [
            "a"
            "b"
          ])
        ];
        percentInASegment = linked [
          (web [ "a/b" ])
          (web [ "a%2Fb" ])
          (web [ "a%252Fb" ])
        ];
        emptySegments = linked [
          (web [ ])
          (web [ "" ])
          (web [
            ""
            ""
          ])
        ];
        importerWithNoOrigin = linked [ (drop (web [ ])) ];
        importerReferredTo = linked [
          (web [ ])
          (srcOf [ "x" ] { l = to "self/web"; })
        ];
        noSources = linked [ ];
        wired =
          linkedWith
            {
              edges."b/app".dbreq = "a/pg";
            }
            [
              (srcOf [ "a" ] { pg = prov "read"; })
              (srcOf [ "b" ] { app = need "read" // to "a/pg"; })
            ];
        aliasSwap = linked [
          (
            srcOf [ "a" ] {
              one = prov "1";
              two = prov "2";
            }
            // {
              alias = {
                one = "two";
                two = "one";
              };
            }
          )
          (web [ "b" ])
        ];
        diamondListedOnce = linked [
          (top 1)
          left
          right
        ];
      };
      expected = {
        aliasSwap = {
          nodes = {
            "a/one" = {
              origin = [ "a" ];
              provides = [ "2" ];
            };
            "a/two" = {
              origin = [ "a" ];
              provides = [ "1" ];
            };
            "b/web" = {
              origin = [ "b" ];
              provides = [ "web" ];
            };
          };
        };
        diamondListedOnce = {
          edges = [
            "left/l -> top/pg"
            "right/r -> top/pg"
          ];
          manifest = [
            "includes left/l -> top/pg"
            "includes right/r -> top/pg"
          ];
          nodes = {
            "left/l" = {
              origin = [ "left" ];
            };
            "right/r" = {
              origin = [ "right" ];
            };
            "top/pg" = {
              origin = [ "top" ];
              provides = [ "read" ];
            };
          };
          resolved = {
            "left/l" = [ "read" ];
            "right/r" = [ "read" ];
          };
        };
        distinct = {
          nodes = {
            "x/web" = {
              origin = [ "x" ];
              provides = [ "web" ];
            };
            "y/web" = {
              origin = [ "y" ];
              provides = [ "web" ];
            };
          };
        };
        distinctReversed = {
          nodes = {
            "x/web" = {
              origin = [ "x" ];
              provides = [ "web" ];
            };
            "y/web" = {
              origin = [ "y" ];
              provides = [ "web" ];
            };
          };
        };
        emptySegments = {
          nodes = {
            "%2F/web" = {
              origin = [
                ""
                ""
              ];
              provides = [ "web" ];
            };
            "/web" = {
              origin = [ "" ];
              provides = [ "web" ];
            };
            "self/web" = {
              origin = [ ];
              provides = [ "web" ];
            };
          };
        };
        importerReferredTo = {
          edges = [ "x/l -> self/web" ];
          manifest = [ "includes x/l -> self/web" ];
          nodes = {
            "self/web" = {
              origin = [ ];
              provides = [ "web" ];
            };
            "x/l" = {
              origin = [ "x" ];
            };
          };
          resolved = {
            "x/l" = [ "web" ];
          };
        };
        importerWithNoOrigin = {
          nodes = {
            "self/web" = {
              origin = [ ];
              provides = [ "web" ];
            };
          };
        };
        noSources = { };
        oneOriginAPrefixOfAnother = {
          nodes = {
            "apps%2Fx/b" = {
              origin = [
                "apps"
                "x"
              ];
              provides = [ "2" ];
            };
            "apps/x" = {
              origin = [ "apps" ];
            };
            "apps/x/b" = {
              origin = [ "apps" ];
              provides = [ "1" ];
            };
          };
        };
        oneSourceAtTwoOrigins = {
          nodes = {
            "x/web" = {
              origin = [ "x" ];
              provides = [ "web" ];
            };
            "y/web" = {
              origin = [ "y" ];
              provides = [ "web" ];
            };
          };
        };
        percentInASegment = {
          nodes = {
            "a%2525252Fb/web" = {
              origin = [ "a%252Fb" ];
              provides = [ "web" ];
            };
            "a%25252Fb/web" = {
              origin = [ "a%2Fb" ];
              provides = [ "web" ];
            };
            "a%252Fb/web" = {
              origin = [ "a/b" ];
              provides = [ "web" ];
            };
          };
        };
        slashInASegment = {
          nodes = {
            "a%252Fb/web" = {
              origin = [ "a/b" ];
              provides = [ "web" ];
            };
            "a%2Fb/web" = {
              origin = [
                "a"
                "b"
              ];
              provides = [ "web" ];
            };
          };
        };
        wired = {
          bound = {
            "b/app" = {
              dbreq = "a/pg";
            };
          };
          edges = [ "b/app -> a/pg" ];
          manifest = [
            "hole b/app -> a/pg via dbreq"
            "includes b/app -> a/pg"
          ];
          nodes = {
            "a/pg" = {
              origin = [ "a" ];
              provides = [ "read" ];
            };
            "b/app" = {
              origin = [ "b" ];
              requires = [ "read" ];
            };
          };
          resolved = {
            "b/app" = [ "read" ];
          };
        };
      };
    };
    test-control-an-open-requirement-is-still-refused = refusedCells {
      link = linked [
        (srcOf [ "a" ] { app = need "read"; })
        (web [ "b" ])
      ];
    };
    test-control-disjoint-union-joins = {
      expr = {
        none = union [ ];
        twoOrigins = union [
          (webAt [ "x" ] "a")
          (webAt [ "y" ] "b")
        ];
        nested = union [
          (genLink.disjointUnion [
            (webAt [ "x" ] "a")
            (webAt [ "y" ] "b")
          ])
          (webAt [ "z" ] "c")
        ];
        # Names are compared, not origins: nothing is lost here.
        oneOriginNoCommonName = union [
          (stamp [ "x" ] { a = prov "a"; })
          (stamp [ "x" ] { b = prov "b"; })
        ];
      };
      expected = {
        nested = {
          nodes = {
            "x/web" = {
              origin = [ "x" ];
              provides = [ "a" ];
            };
            "y/web" = {
              origin = [ "y" ];
              provides = [ "b" ];
            };
            "z/web" = {
              origin = [ "z" ];
              provides = [ "c" ];
            };
          };
          vertices = [
            "x/web"
            "y/web"
            "z/web"
          ];
        };
        none = { };
        oneOriginNoCommonName = {
          nodes = {
            "x/a" = {
              origin = [ "x" ];
              provides = [ "a" ];
            };
            "x/b" = {
              origin = [ "x" ];
              provides = [ "b" ];
            };
          };
          vertices = [
            "x/a"
            "x/b"
          ];
        };
        twoOrigins = {
          nodes = {
            "x/web" = {
              origin = [ "x" ];
              provides = [ "a" ];
            };
            "y/web" = {
              origin = [ "y" ];
              provides = [ "b" ];
            };
          };
          vertices = [
            "x/web"
            "y/web"
          ];
        };
      };
    };
    test-control-the-checks-read-neither-registry-nor-node = {
      expr = {
        link = valueOr "read" (
          builtins.seq (genLink.link { } [
            (dead [ "x" ])
            (dead [ "y" ])
          ]) "answers"
        );
        disjointUnion = valueOr "read" (
          builtins.seq (genLink.disjointUnion [
            {
              graph = throw "read";
              idToNode."x/a" = throw "read";
            }
            {
              graph = throw "read";
              idToNode."y/a" = throw "read";
            }
          ]) "answers"
        );
      };
      expected = {
        link = "answers";
        disjointUnion = "answers";
      };
    };

    test-contributors-merged-before-link-count-a-shared-module-once = {
      expr = {
        importedOnce = merged (baseWith { } { }) { };
        byPath = merged ./_fixtures/shared-base.nix ./_fixtures/shared-base.nix;
        byKey = merged (baseWith keyed { }) (baseWith keyed { });
        byKeyWithFunctions = merged (baseWith keyed (classFn 1)) (baseWith keyed (classFn 2));
      };
      expected = {
        importedOnce = once;
        byPath = once;
        byKey = once;
        byKeyWithFunctions = once;
      };
    };
    # The contrast: with neither path nor key the shared module applies twice.
    test-contributors-merged-before-link-repeat-an-unkeyed-module = {
      expr = {
        oneValue =
          let
            s = baseWith { } { };
          in
          merged s s;
        builtTwice = merged (baseWith { } (classFn 1)) (baseWith { } (classFn 2));
      };
      expected =
        let
          twice = once // {
            edges = [
              "ns/app -> ns/base"
              "ns/base -> ns/helper"
              "ns/base -> ns/helper"
              "ns/web -> ns/base"
            ];
            classCopies = 2;
          };
        in
        {
          oneValue = twice;
          builtTwice = twice;
        };
    };
    test-merging-first-keeps-the-other-refusals = refusedCells {
      openRequirement = mergedWith { } (baseWith keyed { }) (baseWith keyed { });
      twoValuesForOnePort = merged (baseWith { } { }) {
        config.aspects.base.dbcap.provides = [ "write" ];
      };
    };
    # Nothing reports that two unrelated aspects became one; only values that cannot both hold refuse.
    test-unrelated-contributors-with-one-aspect-name-are-combined = {
      expr = {
        differentIncludes = unrelated (plain // { includes = [ "a" ]; }) (plain // { includes = [ "b" ]; });
        portOnOneSide = unrelated (prov "one") plain;
        differentTags = unrelated (prov "one") (prov "two");
      };
      expected = {
        differentIncludes = {
          names = [
            "ns/a"
            "ns/b"
            "ns/web"
          ];
          edges = [
            "ns/web -> ns/a"
            "ns/web -> ns/b"
          ];
          provides = null;
          classCopies = 2;
        };
        portOnOneSide = {
          names = [
            "ns/a"
            "ns/b"
            "ns/web"
          ];
          edges = [ ];
          provides = [ "one" ];
          classCopies = 2;
        };
        differentTags = "refused";
      };
    };
    # One key on two versions drops one in silence, unless each says which version it is.
    test-a-stated-key-refuses-another-version = refusedCells {
      bothState = tagOf [
        (says "v1")
        (says "v2")
      ];
      bothStateSwapped = tagOf [
        (says "v2")
        (says "v1")
      ];
      oneStates = tagOf [
        (says "v1")
        (version "v2" { })
      ];
      oneStatesSwapped = tagOf [
        (version "v2" { })
        (says "v1")
      ];
    };
    test-control-a-key-keeps-one-version = {
      expr = {
        statedAlike = tagOf [
          (says "v1")
          (says "v1")
        ];
        equalDepth = tagOf [
          (version "v1" { })
          (version "v2" { })
        ];
        equalDepthSwapped = tagOf [
          (version "v2" { })
          (version "v1" { })
        ];
        shallowerListedFirst = tagOf [
          (version "v1" { })
          (deeper (version "v2" { }))
        ];
        deeperListedFirst = tagOf [
          (deeper (version "v2" { }))
          (version "v1" { })
        ];
      };
      expected = {
        statedAlike = [ "v1" ];
        equalDepth = [ "v1" ];
        equalDepthSwapped = [ "v2" ];
        shallowerListedFirst = [ "v1" ];
        deeperListedFirst = [ "v1" ];
      };
    };
    # The rule for one key is nixpkgs' own: the shallower import wins, then list order.
    test-one-key-keeps-the-module-nixpkgs-keeps = {
      expr = {
        deeperListedFirst = bothEngines [
          (deeper (versionList "v2"))
          (versionList "v1")
        ];
        shallowerListedFirst = bothEngines [
          (versionList "v1")
          (deeper (versionList "v2"))
        ];
        equalDepth = bothEngines [
          (versionList "v2")
          (versionList "v1")
        ];
      };
      expected = {
        deeperListedFirst = {
          gen = [ "v1" ];
          nixpkgs = [ "v1" ];
        };
        shallowerListedFirst = {
          gen = [ "v1" ];
          nixpkgs = [ "v1" ];
        };
        equalDepth = {
          gen = [ "v2" ];
          nixpkgs = [ "v2" ];
        };
      };
    };
  };
}
