# What `link` reports of an aspect that is itself a guard, or a fragment carrier, and what it refuses
# when two different aspects claim one name. Neither kind of aspect is a node: nothing fires it.
{
  genLink,
  genMerge,
  aspects,
  mkAspectRegistry,
  ...
}:
let
  f = import ./_fixtures/guard-aspects.nix {
    inherit
      genLink
      genMerge
      aspects
      mkAspectRegistry
      ;
  };
  inherit (f)
    hole
    linkMe
    one
    wholeRows
    row
    left
    foreign
    unmarked
    guardedUnder
    asSource
    local
    guard
    ;
  refused = v: !(builtins.tryEval (builtins.deepSeq v true)).success;

  never = aspects.guard (aspects.pred.not aspects.pred.always);
  moduleFn =
    { config, ... }:
    {
      includes = [ ];
    };

  # Every projection of a link over one source.
  projections =
    registry:
    let
      linked = genLink.link { } [ (asSource registry) ];
    in
    [
      linked.graph.edges
      (map (n: n.node.description) (builtins.attrValues linked.nodes))
      linked.manifest
      linked.bound
      linked.resolved
    ];
  exposed =
    registry:
    builtins.filter (v: !(refused v)) (
      [
        (builtins.mapAttrs (_: n: n.description) (genLink.normalize registry).nodesByKey)
        (genLink.normalize registry).edges
        (genLink.normalize registry).refByToken
      ]
      ++ projections registry
    );

  edgeEnds = registry: map (e: "${e.from} -> ${e.to}") (genLink.normalize registry).edges;
in
{
  # ── one row per guard aspect; nothing is refused and nothing becomes a node ──────────────────
  flake.tests.guard-aspects.test-a-guard-with-a-hole-has-a-row = {
    expr =
      let
        linked = one { web = guard hole; };
      in
      {
        rows = wholeRows linked;
        nodes = builtins.attrNames linked.nodes;
      };
    expected = {
      rows = [ (row false "me/web") ];
      nodes = [
        "them/apps"
        "them/apps/media"
        "them/apps/media/pg"
      ];
    };
  };
  flake.tests.guard-aspects.test-a-false-guard-has-the-same-row = {
    expr = wholeRows (one {
      web = never hole;
    });
    expected = [ (row false "me/web") ];
  };
  flake.tests.guard-aspects.test-a-nested-guard-has-a-row = {
    expr = wholeRows (one {
      apps = {
        nixos = { };
        web = guard hole;
      };
    });
    expected = [ (row false "me/apps/web") ];
  };
  # Placed at a second aspect position by value, a guard is a declaration of its own there.
  flake.tests.guard-aspects.test-a-guard-declared-again-from-its-value-has-its-own-row = {
    expr = wholeRows (linkMe [
      (c: {
        web = guard hole;
        copy = c.web;
      })
    ]);
    expected = [
      (row false "me/copy")
      (row false "me/web")
    ];
  };
  flake.tests.guard-aspects.test-a-carrier-with-an-unconditional-fragment-is-mixed = {
    expr = wholeRows (linkMe [
      (_: {
        web = hole;
        fn = moduleFn;
        both = guard hole;
      })
      (_: {
        web = guard { nixos = { }; };
        fn = guard { nixos = { }; };
        both = guard { nixos = { }; };
      })
    ]);
    expected = [
      (row false "me/both")
      (row true "me/fn")
      (row true "me/web")
    ];
  };

  # ── the plain twins ──────────────────────────────────────────────────────────────────────────
  flake.tests.guard-aspects.test-control-the-plain-twin-still-refuses = {
    expr = refused (one { web = hole; }).manifest;
    expected = true;
  };
  flake.tests.guard-aspects.test-control-a-wired-plain-twin-has-no-guard-row = {
    expr = map (r: r.kind) (
      (genLink.link { edges."me/web".dbreq = "them/apps/media/pg"; } [
        (f.srcOf [ "them" ] f.provider)
        (f.meOf [ (_: { web = hole; }) ])
      ]).manifest
    );
    expected = [ "hole" ];
  };
  # A guard aspect beside an unwired plain aspect excuses nothing.
  flake.tests.guard-aspects.test-a-guard-excuses-no-plain-hole = {
    expr =
      refused
        (one {
          web = guard hole;
          api = hole;
        }).manifest;
    expected = true;
  };

  # ── one row per declaration, however often it is placed or included ──────────────────────────
  flake.tests.guard-aspects.test-an-alias-included-through-two-levels-is-one-row = {
    expr =
      let
        registry =
          (f.meOf [
            (c: {
              web = guard hole;
              mid = {
                nixos = { };
                includes = [ c.web ];
              };
              top = {
                nixos = { };
                includes = [ c.mid ];
              };
            })
          ]).registry;
        linked = genLink.link { } [
          {
            registry = registry // {
              alias = registry.web;
            };
            keySemantics = { };
            origin = [ "me" ];
          }
        ];
      in
      map (r: "${r.kind} ${r.from}") linked.manifest;
    expected = [
      "guard me/mid"
      "guardAspect me/web"
    ];
  };

  # ── no body is fired or read ────────────────────────────────────────────────────────────────
  # A registry written by hand, so that a condition and a body that throw reach the library.
  flake.tests.guard-aspects.test-a-row-reads-neither-condition-nor-body = {
    expr = map (r: { inherit (r) kind from mixed; }) (
      (genLink.link { } [
        (asSource {
          web = {
            __guard = true;
            condition = throw "condition read";
            body = throw "body read";
            name = "web";
            meta.loc = [ "web" ];
          };
          mx = {
            __guard = true;
            name = "mx";
            meta.loc = [ "mx" ];
            fragments = [
              {
                kind = "record";
                condition = throw "condition read";
                body = throw "body read";
              }
              {
                kind = "unconditional";
                body = throw "body read";
              }
            ];
          };
        })
      ]).manifest
    );
    expected = [
      {
        kind = "guardAspect";
        from = "left/mx";
        mixed = true;
      }
      {
        kind = "guardAspect";
        from = "left/web";
        mixed = false;
      }
    ];
  };
  # The fragments are read for `mixed` alone: a row's other fields need none of them.
  flake.tests.guard-aspects.test-fragments-are-read-for-the-mixed-field-alone = {
    expr = map (r: r.from) (
      (genLink.link { } [
        (asSource {
          mx = {
            __guard = true;
            name = "mx";
            meta.loc = [ "mx" ];
            fragments = throw "fragments read";
          };
        })
      ]).manifest
    );
    expected = [ "left/mx" ];
  };

  # ── the published order takes a whole-guard row ──────────────────────────────────────────────
  flake.tests.guard-aspects.test-a-mixed-manifest-sorts-from-either-end = {
    expr =
      let
        linked = genLink.link { edges."me/web".dbreq = "them/apps/media/pg"; } [
          (f.srcOf [ "them" ] f.provider)
          (f.meOf [
            (_: {
              web = hole // {
                includes = builtins.genList (
                  i: if i == 2 || i == 10 then guard { } else aspects.keyRef "them/apps/media/pg"
                ) 11;
              };
              first = guard hole;
              second = guard hole;
              mx = hole;
            })
            (_: { mx = guard { nixos = { }; }; })
          ])
        ];
        show =
          r:
          if r.kind == "guardAspect" then
            "guardAspect ${r.from} ${builtins.toJSON r.mixed}"
          else if r.kind == "guard" then
            "guard ${r.from} ${toString r.position}"
          else
            "${r.kind} ${r.from} ${r.to}";
        rows = linked.manifest;
        reversed = builtins.genList (i: builtins.elemAt rows (builtins.length rows - 1 - i)) (
          builtins.length rows
        );
        old = builtins.filter (r: r.kind != "guardAspect") rows;
        distinct = builtins.foldl' (acc: s: if builtins.elem s acc then acc else acc ++ [ s ]) [ ];
      in
      {
        ordered = distinct (map show rows);
        reversed = distinct (map show (genLink.order reversed));
        rotated = distinct (map show (genLink.order (builtins.tail rows ++ [ (builtins.head rows) ])));
        oldAlone = distinct (map show (genLink.order old));
      };
    expected =
      let
        old = [
          "guard me/web 2"
          "guard me/web 10"
          "hole me/web them/apps/media/pg"
          "includes me/web them/apps/media/pg"
        ];
        all = old ++ [
          "guardAspect me/first false"
          "guardAspect me/mx true"
          "guardAspect me/second false"
        ];
      in
      {
        ordered = all;
        reversed = all;
        rotated = all;
        oldAlone = old;
      };
  };

  # ── two different aspects under one name ─────────────────────────────────────────────────────
  flake.tests.guard-aspects.test-control-the-two-claims-share-a-name-and-differ-in-identity = {
    expr = {
      keys = left.b.key == foreign.b.key;
      ids = left.b.id_hash == foreign.b.id_hash;
    };
    expected = {
      keys = true;
      ids = false;
    };
  };
  flake.tests.guard-aspects.test-neither-survivor-is-exposed-in-either-order = {
    expr = {
      first = exposed (left // { aa = foreign.b; });
      last = exposed (left // { zz = foreign.b; });
    };
    expected = {
      first = [ ];
      last = [ ];
    };
  };
  # A guard carries no identity of its own that a source declared, so it is told apart from no aspect:
  # the plain one is served and the guard has its row, under the same namespace or another.
  flake.tests.guard-aspects.test-a-guard-beside-an-aspect-of-its-name-serves-the-aspect-and-reports-the-guard = {
    expr =
      let
        both =
          plain: guardPrefix:
          let
            linked = genLink.link { } [ (asSource (plain // { aa = (guardedUnder guardPrefix).b; })) ];
          in
          {
            served = map (n: n.node.description) (builtins.attrValues linked.nodes);
            rows = wholeRows linked;
          };
      in
      {
        none = both left [ ];
        same = both foreign [ "base" ];
        plainOnly = both foreign [ ];
        guardOnly = both left [ "base" ];
      };
    expected =
      let
        rows = [ (row false "left/b") ];
      in
      {
        none = {
          served = [ "left" ];
          inherit rows;
        };
        same = {
          served = [ "foreign" ];
          inherit rows;
        };
        plainOnly = {
          served = [ "foreign" ];
          inherit rows;
        };
        guardOnly = {
          served = [ "left" ];
          inherit rows;
        };
      };
  };

  # ── a guard the aspect type did not declare has no path and no row ───────────────────────────
  flake.tests.guard-aspects.test-a-guard-put-into-the-registry-by-hand-has-no-row = {
    expr =
      let
        linked = genLink.link { } [
          (asSource (
            left
            // {
              named = guard { nixos = { }; } // {
                name = "named";
              };
              bare = guard { nixos = { }; };
            }
          ))
        ];
      in
      builtins.deepSeq linked.manifest {
        rows = wholeRows linked;
        nodes = builtins.attrNames linked.nodes;
      };
    expected = {
      rows = [ ];
      nodes = [ "left/b" ];
    };
  };

  # ── the whole manifest reads nothing that no one asked for ───────────────────────────────────
  # A plain definition beside a guard holds a nested aspect that throws. `mixed` is answered without
  # reading it, for the carrier and for one carried by value to a second aspect.
  flake.tests.guard-aspects.test-the-whole-manifest-reads-no-nested-aspect-of-a-carrier = {
    expr =
      let
        linked = linkMe [
          (_: { web.child = throw "nested read"; })
          (c: {
            web = guard { nixos = { }; };
            copy = c.web;
          })
        ];
      in
      builtins.deepSeq linked.manifest (wholeRows linked);
    expected = [
      (row true "me/copy")
      (row true "me/web")
    ];
  };
  flake.tests.guard-aspects.test-control-one-claim-serves-every-projection = {
    expr = builtins.length (exposed left);
    expected = 8;
  };
  # The limit: two sources that declare no namespace mint one identity for one name, so nothing tells
  # their aspects apart and one of them is served.
  flake.tests.guard-aspects.test-claims-with-one-identity-are-not-told-apart = {
    expr = {
      ids = left.b.id_hash == unmarked.b.id_hash;
      served = (genLink.normalize (left // { aa = unmarked.b; })).nodesByKey.b.description;
    };
    expected = {
      ids = true;
      served = "unmarked";
    };
  };

  # ── a second placement of one aspect ─────────────────────────────────────────────────────────
  flake.tests.guard-aspects.test-a-second-placement-adds-an-edge-and-no-node = {
    expr = {
      once = edgeEnds local;
      placed = edgeEnds (local // { aa = local.role; });
      nodes = builtins.attrNames (genLink.normalize (local // { aa = local.role; })).nodesByKey;
    };
    expected = {
      once = [ "role -> b" ];
      placed = [
        "role -> b"
        "role -> b"
      ];
      nodes = [
        "b"
        "role"
      ];
    };
  };
  flake.tests.guard-aspects.test-control-two-authored-includes-are-two-edges = {
    expr = edgeEnds (
      f.prefixed [ ] {
        role.includes = [
          "b"
          "b"
        ];
        b.description = "B";
      }
    );
    expected = [
      "role -> b"
      "role -> b"
    ];
  };
}
