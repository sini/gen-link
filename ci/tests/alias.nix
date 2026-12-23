# `alias` RENAMES ASPECTS INSIDE ONE SOURCE, AND A RENAME THAT LOSES ONE IS REFUSED.
#
# The refusals here are booleans; `ci/tests-error.nix` (`alias-refusals`) pins which refusal it was.
{
  genLink,
  genMerge,
  aspects,
  mkAspectRegistry,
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
    ;

  plain.nixos = { };
  prov = tag: plain // { dbcap.provides = [ tag ]; };
  need = tag: plain // { dbreq.requires = [ tag ]; };

  sourceAt =
    origin: tree: alias:
    srcOf origin tree // { inherit alias; };
  at = sourceAt [ "a" ];
  two = at {
    one = prov "one";
    two = prov "two";
  };
  three = at {
    one = prov "one";
    two = prov "two";
    zed = prov "zed";
  };
  nested = at {
    apps.x = prov "x";
    tool = prov "tool";
  };
  percent = at {
    one = prov "one";
    "a%" = prov "percent";
  };
  provider = srcOf [ "p" ] { pg = prov "read"; };
  toProvider = plain // {
    includes = [ (aspects.keyRef "p/pg") ];
  };

  joinedWith =
    second:
    let
      s = srcOf [ "a" ] { one = prov "one"; };
    in
    s
    // {
      registry = s.registry // {
        again = s.registry.one // second;
      };
    };

  valueOr =
    refused: v:
    let
      t = builtins.tryEval (builtins.deepSeq v v);
    in
    if t.success then t.value else refused;

  # Which aspect holds each name, told by the tag it provides, and every edge.
  linked =
    sources:
    let
      r = genLink.link { } sources;
    in
    valueOr "refused" {
      names = builtins.mapAttrs (_: n: n.node.dbcap.provides or null) r.nodes;
      edges = map (e: "${e.from} -> ${e.to}") r.graph.edges;
    };
  stamped =
    source: alias:
    valueOr "refused" (
      builtins.attrNames
        (genLink.originStamp { inherit alias; } [ "a" ] (genLink.normalize source.registry)).idToNode
    );
  fieldsOf =
    source:
    let
      r = genLink.link { } [ source ];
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

  allRefused = builtins.mapAttrs (_: _: "refused");
  refusedCells = cases: {
    expr = cases;
    expected = allRefused cases;
  };
  unrenamed = {
    names = {
      "a/one" = [ "one" ];
      "a/two" = [ "two" ];
    };
    edges = [ ];
  };
in
{
  flake.tests.alias = {
    test-a-taken-name-is-refused-from-either-side = refusedCells {
      earlierOntoLater = linked [ (two { one = "two"; }) ];
      laterOntoEarlier = linked [ (two { two = "one"; }) ];
    };
    test-two-aliases-to-one-free-name-are-refused = refusedCells {
      link = linked [
        (three {
          one = "new";
          two = "new";
        })
      ];
    };
    test-a-taken-name-in-another-spelling-is-refused = refusedCells {
      trailingSlash = linked [ (two { one = "two/"; }) ];
      leadingSlash = linked [ (two { one = "/two"; }) ];
      emptyPart = linked [ (nested { tool = "apps//x"; }) ];
      # The occupant's key is `a%25`: the alias equals its name and not its key.
      escaped = linked [ (percent { one = "a%"; }) ];
    };
    test-a-parent-path-is-a-taken-name = refusedCells {
      link = linked [ (nested { tool = "apps"; }) ];
    };
    test-a-collision-cannot-keep-the-lost-aspects-edge = refusedCells {
      link = linked [
        provider
        (at {
          one = plain;
          two = toProvider;
        } { one = "two"; })
      ];
    };
    test-a-collision-cannot-hide-an-open-requirement = refusedCells {
      link = linked [
        (at {
          aa = plain;
          zz = need "read";
        } { zz = "aa"; })
      ];
    };
    test-a-key-the-source-lacks-is-refused = refusedCells {
      alone = linked [ (two { on = "three"; }) ];
      besideAGoodKey = linked [
        (two {
          one = "three";
          tow = "four";
        })
      ];
      # Keys are compared as `normalize` renders them.
      anotherSpelling = linked [ (two { "one/" = "three"; }) ];
    };
    test-an-alias-that-is-not-a-set-is-refused-at-both-doors = refusedCells {
      linkString = linked [ (two "one") ];
      linkList = linked [ (two [ ]) ];
      stampString = stamped (two { }) "one";
      stampList = stamped (two { }) [ ];
    };
    test-origin-stamp-refuses-both-defects = refusedCells {
      collision = stamped (two { }) { one = "two"; };
      unknown = stamped (two { }) { on = "three"; };
    };
    test-every-field-refuses-a-collision = refusedCells (
      fieldsOf (two {
        one = "two";
      })
    );
    test-every-field-refuses-an-unknown-key = refusedCells (
      fieldsOf (two {
        on = "three";
      })
    );

    # No alias here: the registry itself, joined by hand, files one aspect under a second key.
    test-one-aspect-under-two-keys-is-refused-without-an-alias =
      let
        source = joinedWith { key = "other"; };
      in
      refusedCells {
        link = linked [ source ];
        originStamp = stamped source { };
      };
    # The same join, lawful: the second mention keeps the aspect's own key.
    test-control-the-same-join-under-one-key-answers =
      let
        source = joinedWith { };
      in
      {
        expr = {
          link = (linked [ source ]).names or "refused";
          originStamp = stamped source { };
        };
        expected = {
          link."a/one" = [ "one" ];
          originStamp = [ "a/one" ];
        };
      };

    test-control-every-field-answers = {
      expr = fieldsOf (two {
        one = "three";
      });
      expected = {
        graph = "answers";
        manifest = "answers";
        nodes = "answers";
        bound = "answers";
        resolved = "answers";
      };
    };
    test-control-no-renames-at-both-doors = {
      expr = {
        empty = linked [ (two { }) ];
        null_ = linked [ (two null) ];
        stampEmpty = stamped (two { }) { };
        stampNull = stamped (two { }) null;
      };
      expected = {
        empty = unrenamed;
        null_ = unrenamed;
        stampEmpty = [
          "a/one"
          "a/two"
        ];
        stampNull = [
          "a/one"
          "a/two"
        ];
      };
    };
    test-control-an-injective-alias-renames = {
      expr = builtins.mapAttrs (_: s: (linked [ s ]).names or "refused") {
        free = two { one = "three"; };
        swap = two {
          one = "two";
          two = "one";
        };
        occupantMovesToo = three {
          one = "two";
          two = "three";
        };
        toItself = two { one = "one"; };
        besideAPercent = percent { one = "b%"; };
      };
      expected = {
        free = {
          "a/three" = [ "one" ];
          "a/two" = [ "two" ];
        };
        swap = {
          "a/one" = [ "two" ];
          "a/two" = [ "one" ];
        };
        occupantMovesToo = {
          "a/two" = [ "one" ];
          "a/three" = [ "two" ];
          "a/zed" = [ "zed" ];
        };
        toItself = unrenamed.names;
        besideAPercent = {
          "a/b%25" = [ "one" ];
          "a/a%25" = [ "percent" ];
        };
      };
    };
    test-control-origin-stamp-renames = {
      expr = stamped (two { }) { one = "three"; };
      expected = [
        "a/three"
        "a/two"
      ];
    };
    test-control-one-new-name-under-two-origins = {
      expr =
        (linked [
          (two { one = "x"; })
          (sourceAt [ "b" ] { one = prov "b"; } { one = "x"; })
        ]).names;
      expected = {
        "a/two" = [ "two" ];
        "a/x" = [ "one" ];
        "b/x" = [ "b" ];
      };
    };
    # Visited twice by `normalize`, and still one aspect.
    test-control-an-aspect-mentioned-twice-by-value-is-one = {
      expr =
        let
          s = at { one = prov "one"; } { one = "three"; };
        in
        (linked [
          (
            s
            // {
              registry = s.registry // {
                again = s.registry.one;
              };
            }
          )
        ]).names;
      expected."a/three" = [ "one" ];
    };
    test-control-a-rename-moves-both-ends-of-an-edge = {
      expr = {
        source =
          (linked [
            provider
            (at {
              one = toProvider;
              two = plain;
            } { one = "three"; })
          ]).edges;
        target =
          (linked [
            (at {
              one = plain;
              two = plain // {
                includes = [ "one" ];
              };
            } { one = "three"; })
          ]).edges;
      };
      expected = {
        source = [ "a/three -> p/pg" ];
        target = [ "a/two -> a/three" ];
      };
    };
    test-control-an-open-requirement-is-still-refused = refusedCells {
      link = linked [
        (at {
          aa = plain;
          zz = need "read";
        } { })
      ];
    };
  };
}
