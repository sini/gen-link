# The refined contract through `link`: which provider values an edge admits. The filler's `<facet>.value`
# is judged by the hole's refined type, the base type first and whole, then the conditions, on the value
# an ordinary option of that type would hold. `tests-error.nix` (`refined-refusals`) has the texts.
#
# Each table lists links that must be accepted, and links that must be refused.
{
  lib,
  genLink,
  genMerge,
  genSchema,
  aspects,
  mkAspectRegistry,
  ...
}:
let
  inherit
    (import ./_fixtures/refined.nix {
      inherit
        genLink
        genMerge
        genSchema
        aspects
        mkAspectRegistry
        ;
    })
    slot
    rawSlot
    mergingOnly
    written
    capability
    refinedFacet
    vocabulary
    refined
    sourceOf
    edge
    valued
    twice
    links
    serves
    guard
    ;
  inherit (genMerge)
    types
    mkOption
    mkForce
    mkDefault
    mkIf
    mkMerge
    ;

  not22 = x: x != 22;
  port = refined types.int not22;
  positive = refined types.int (v: v > 0);
  hasNoAdmin = x: !(x ? admin);
  record =
    default:
    types.submodule {
      options.port = mkOption {
        type = types.int;
        inherit default;
      };
      options.host = mkOption {
        type = types.str;
        default = "db";
      };
    };
  foreignRecord =
    default:
    lib.types.submodule {
      options.port = lib.mkOption {
        type = lib.types.int;
        inherit default;
      };
    };
  recordNot22 = base: refined base (v: v.port != 22);
  portOrName = types.enum "port" [
    22
    5432
  ];
  textOrInt = lib.types.coercedTo lib.types.str lib.toInt lib.types.int;
  textPort = refined textOrInt not22;
  always = base: refined base (_: true);
  # A type's own merge, which refuses 22 and serves any other value.
  refuses22 =
    _: definitions:
    if (builtins.head definitions).value == 22 then
      throw "22 is refused while merging"
    else
      (builtins.head definitions).value;
  # nixpkgs' `addCheck`: the predicate is stated in the rewritten `check` alone.
  addCheck = type: extra: type // { check = v: type.check v && extra v; };

  cells =
    verdict: table:
    lib.mapAttrs' (name: result: {
      name = "test-${name}";
      value = {
        expr = links result;
        expected = verdict;
      };
    }) table;

  # A row of a wrapped or defaulted value, read beside an ordinary option of the same type.
  beside =
    verdict: table:
    lib.mapAttrs' (name: row: {
      name = "test-${name}";
      value = {
        expr = {
          link = links (valued row.type row.value);
          option = serves row.type row.value;
        };
        expected = {
          link = verdict;
          option = row.option or verdict;
        };
      };
    }) table;
in
{
  # ── WHAT IS JUDGED ──
  flake.tests.refined-link-accepted = cells true {
    an-integer-is-an-integer = valued (refined types.int builtins.isInt) 5432;
    a-good-list = valued (refined (types.listOf types.int) (builtins.all (x: x > 0))) [
      1
      2
    ];
    a-written-null-under-a-nullable-type = valued (refined (types.nullOr types.int) not22) null;
    a-value-that-has-a-requires-field = valued (refined types.raw builtins.isAttrs) {
      requires = [ "net" ];
    };
    a-record-with-its-own-value-field = valued (always types.raw) {
      name = "MTU";
      value = 1500;
    };
    a-value-beside-provided-tags = edge {
      type = port;
      provider.port = {
        value = 5432;
        provides = [ "db" ];
      };
    };
    a-tag-the-hole-asks-for = edge {
      type = port;
      hole.requires = [ "admin" ];
      provider = {
        port.value = 5432;
        dbcap.provides = [ "admin" ];
      };
    };
    a-provider-that-declares-the-facet-as-a-capability = edge {
      type = port;
      dbVocabulary = vocabulary port // {
        port = capability;
      };
      provider.port.value = 5432;
    };
    a-wrapped-refined-type-that-holds = valued (addCheck positive (v: v != 7)) 8;
    an-unlinked-provider-that-throws = edge {
      type = port;
      provider.port.value = 5432;
      others.spare.port.value = throw "the spare provider was read";
    };
    an-error-in-class-content = edge {
      type = port;
      provider = {
        port.value = 5432;
        nixos.a = throw "the class content was read";
      };
    };
    an-unread-part-that-throws = valued (refined types.raw (v: v ? a)) {
      a = throw "the value was read below its names";
    };
    the-readme-example = valued positive 5432;
  };

  flake.tests.refined-link-refused = cells false {
    a-forbidden-integer = valued port 22;
    text-for-an-integer = valued port "5432";
    text-before-an-arithmetic-condition = valued positive "5432";
    the-readme-example-below-zero = valued positive (-1);
    a-wrong-list-element = valued (always (types.listOf types.int)) [
      1
      "a"
    ];
    a-condition-that-is-always-false = valued (refined types.int (_: false)) 5432;
    a-condition-that-answers-text = valued (refined types.int (_: "yes")) 5432;
    a-condition-that-throws = valued (refined types.int (_: throw "no answer")) 5432;
    a-wrapped-refined-type-that-fails = valued (addCheck positive (v: v != 7)) 7;
    a-tag-the-provider-lacks = edge {
      type = port;
      hole.requires = [ "admin" ];
      provider.port.value = 5432;
    };
    a-wrong-value-beside-the-tags-the-hole-asks-for = edge {
      type = port;
      hole.requires = [ "admin" ];
      provider.port = {
        value = 22;
        provides = [ "admin" ];
      };
    };
    a-requires-that-is-not-a-list = edge {
      type = port;
      hole.requires = "admin";
      provider.port.value = 5432;
    };
    nothing-set = edge {
      type = port;
      provider.nixos = { };
    };
    nothing-set-under-a-nullable-type = edge {
      type = refined (types.nullOr types.int) not22;
      provider.nixos = { };
    };
    a-misspelt-field = edge {
      type = port;
      provider.port.vale = 5432;
    };
    a-misspelt-field-beside-the-value = edge {
      type = port;
      provider.port = {
        value = 5432;
        vale = 22;
      };
    };
    a-bare-value = edge {
      type = port;
      provider.port = 5432;
    };
    a-bare-record-with-its-own-value-field = edge {
      type = always types.raw;
      provider.port = {
        name = "MTU";
        value = 1500;
      };
    };
    a-function-for-the-slot = edge {
      type = port;
      provider.port = { host, ... }: { value = 5432; };
    };
    a-guard-for-the-slot = edge {
      type = port;
      provider.port = guard { value = 5432; };
    };
    a-function-for-the-value = valued port ({ host, ... }: 5432);
    a-forced-function-for-the-value = valued port (mkForce ({ host, ... }: 5432));
    a-guard-for-the-value = valued (always types.raw) (guard {
      value = 5432;
    });
    a-forced-guard-for-the-value = valued (always types.raw) (
      mkForce (guard {
        value = 5432;
      })
    );
    a-provider-whose-source-declares-no-such-facet = edge {
      type = port;
      dbVocabulary.nixos.category = "class";
      provider.nixos = { };
    };
    a-value-reached-only-through-an-include = edge {
      type = port;
      filler = "db/tuned";
      provider.port.value = 5432;
      others.tuned.includes = [ "postgres" ];
    };
    a-list-for-the-type = valued [
      {
        check = not22;
        message = "bad port";
      }
    ] 5432;
    a-bare-type-for-the-type = valued types.int 5432;
  };

  # ── THE FACET ENTRY AND THE TAGS ──
  # A `refinedType` under any other contract would never be read, and every value would pass.
  flake.tests.refined-link-entry =
    let
      under =
        entry:
        links (
          genLink.link { edges."app/wiki".port = "db/postgres"; } [
            (sourceOf "db" { port = entry; } [ { postgres.port.value = 5432; } ])
            (sourceOf "app" { port = entry; } [ { wiki.port.requires = [ ]; } ])
          ]
        );
      tagged =
        tag:
        links (
          genLink.link { edges."app/wiki".dbcap = "db/postgres"; } [
            (sourceOf "db" (vocabulary port) [ { postgres.dbcap.provides = [ "read" ]; } ])
            (sourceOf "app" (vocabulary port) [ { wiki.dbcap.requires = [ tag ]; } ])
          ]
        );
    in
    {
      test-control-the-contract-is-spelt = {
        expr = under (refinedFacet port);
        expected = true;
      };
      test-the-contract-is-missing = {
        expr = under (removeAttrs (refinedFacet port) [ "contract" ]);
        expected = false;
      };
      test-the-contract-is-misspelt = {
        expr = under (refinedFacet port // { contract = "refine"; });
        expected = false;
      };
      test-control-a-capability-hole = {
        expr = map tagged [
          "read"
          "admin"
        ];
        expected = [
          true
          false
        ];
      };
    };

  # ── WHEN ──
  flake.tests.refined-link-forcing = {
    test-the-call-alone-checks-nothing = {
      expr = (builtins.tryEval (builtins.seq (valued port 22) true)).success;
      expected = true;
    };
    test-any-field-checks-every-edge = {
      expr = map (field: (builtins.tryEval (builtins.seq (valued port 22).${field} true)).success) [
        "graph"
        "manifest"
        "nodes"
        "bound"
        "resolved"
      ];
      expected = [
        false
        false
        false
        false
        false
      ];
    };
  };

  # ── WHAT THE CONDITIONS READ ──
  flake.tests.refined-link-held-accepted = beside true {
    a-default = {
      type = port;
      value = mkDefault 5432;
    };
    a-merge-whose-default-is-forbidden = {
      type = port;
      value = mkMerge [
        (mkDefault 22)
        5432
      ];
    };
    a-merge-whose-other-branch-is-off = {
      type = port;
      value = mkMerge [
        (mkIf false 22)
        5432
      ];
    };
    a-record-written = {
      type = recordNot22 (record 22);
      value.port = 5432;
    };
    a-record-by-default = {
      type = recordNot22 (record 5432);
      value = { };
    };
    a-forced-record = {
      type = recordNot22 (record 22);
      value = mkForce { port = 5432; };
    };
    a-condition-on-another-fields-default = {
      type = refined (record 5432) (v: v.host == "db");
      value.port = 1;
    };
    a-nixpkgs-record-by-default = {
      type = recordNot22 (foreignRecord 5432);
      value = { };
    };
    text-coerced-to-a-good-port = {
      type = always textPort;
      value = "23";
    };
    coerced-text-in-a-set = {
      type = refined (types.attrsOf textPort) hasNoAdmin;
      value.ssh = "23";
    };
    coerced-text-in-a-list = {
      type = refined (types.listOf textPort) (v: builtins.length v < 3);
      value = [ "23" ];
    };
    a-type-whose-merge-throws = {
      type = always (
        types.mkOptionType {
          name = "picky";
          check = builtins.isInt;
          merge = refuses22;
        }
      );
      value = 23;
    };
    a-refined-base-that-reads-a-default = {
      type = always (refined (record 5) (v: v.port != 9));
      value = { };
    };
    a-refined-base-that-reads-the-coerced-value = {
      type = always (refined textOrInt builtins.isInt);
      value = "23";
    };
    an-enum = {
      type = refined portOrName not22;
      value = 5432;
    };
  };

  flake.tests.refined-link-held-refused = beside false {
    a-forced-integer = {
      type = port;
      value = mkForce 22;
    };
    a-default-integer = {
      type = port;
      value = mkDefault 22;
    };
    an-integer-under-mkIf = {
      type = port;
      value = mkIf true 22;
    };
    a-merge-whose-default-is-allowed = {
      type = port;
      value = mkMerge [
        (mkDefault 5432)
        22
      ];
    };
    a-forced-set = {
      type = refined (types.attrsOf types.int) hasNoAdmin;
      value = mkForce { admin = 1; };
    };
    a-default-set = {
      type = refined (types.attrsOf types.int) hasNoAdmin;
      value = mkDefault { admin = 1; };
    };
    a-set-under-mkIf = {
      type = refined (types.attrsOf types.int) hasNoAdmin;
      value = mkIf true { admin = 1; };
    };
    a-forced-field-of-a-set = {
      type = refined (types.attrsOf types.int) (v: v.ssh != 22);
      value.ssh = mkForce 22;
    };
    a-forced-list-element = {
      type = refined (types.listOf types.int) (builtins.all not22);
      value = [ (mkForce 22) ];
    };
    a-forced-raw-value = {
      type = refined types.raw not22;
      value = mkForce 22;
    };
    text-coerced-to-a-forbidden-port = {
      type = textPort;
      value = "22";
    };
    text-coerced-under-a-refined-base = {
      type = always textPort;
      value = "22";
    };
    # No condition reads the element or the merged value here: the base type's own merge is what refuses.
    coerced-text-in-a-set = {
      type = refined (types.attrsOf textPort) hasNoAdmin;
      value.ssh = "22";
    };
    coerced-text-in-a-list = {
      type = refined (types.listOf textPort) (v: builtins.length v < 3);
      value = [ "22" ];
    };
    a-type-whose-merge-throws = {
      type = always (
        types.mkOptionType {
          name = "picky";
          check = builtins.isInt;
          merge = refuses22;
        }
      );
      value = 22;
    };
    a-record-written = {
      type = recordNot22 (record 5432);
      value.port = 22;
    };
    a-record-by-default = {
      type = recordNot22 (record 22);
      value = { };
    };
    a-record-with-text-for-the-port = {
      type = recordNot22 (record 5432);
      value.port = "5432";
    };
    a-record-with-an-unknown-field = {
      type = recordNot22 (record 5432);
      value.prot = 1;
    };
    a-record-written-as-a-function = {
      type = recordNot22 (record 5432);
      value = { ... }: { port = 22; };
    };
    a-nixpkgs-record-by-default = {
      type = recordNot22 (foreignRecord 22);
      value = { };
    };
    a-refined-base-that-reads-a-default = {
      type = always (refined (record 9) (v: v.port != 9));
      value = { };
    };
    a-forced-enum-member = {
      type = refined portOrName not22;
      value = mkForce 22;
    };
    a-value-outside-the-enum = {
      type = refined portOrName not22;
      value = 23;
    };
    # A hole asks for something to be offered. An option serves the type's empty value here, and
    # nobody wrote that value.
    an-integer-switched-off = {
      type = port;
      value = mkIf false 5432;
    };
    a-nullable-integer-switched-off = {
      type = refined (types.nullOr types.int) not22;
      value = mkIf false 5432;
      option = true;
    };
    a-set-switched-off = {
      type = refined (types.attrsOf types.int) hasNoAdmin;
      value = mkIf false { ssh = 1; };
      option = true;
    };
    a-record-switched-off = {
      type = recordNot22 (record 5432);
      value = mkIf false { };
      option = true;
    };
  };

  # ── TWO MODULES, ONE SLOT ──
  flake.tests.refined-link-two-modules = {
    test-the-stronger-slot-definition-is-judged = {
      expr = [
        (links (twice port rawSlot (mkDefault { value = 22; }) { value = 5432; }))
        (links (twice port rawSlot (mkDefault { value = 5432; }) { value = 22; }))
      ];
      expected = [
        true
        false
      ];
    };
    test-a-raw-slot-merges-nothing-inside = {
      expr = [
        (links (twice port rawSlot { value = 5432; } { value = 5432; }))
        (links (twice port rawSlot { value = mkDefault 22; } { value = 5432; }))
        (links (twice port rawSlot { value = 5432; } { provides = [ "db" ]; }))
      ];
      expected = [
        true
        false
        false
      ];
    };
    test-a-merging-slot-merges-fields-and-priorities = {
      expr = [
        (links (twice port slot { value = 5432; } { provides = [ "db" ]; }))
        (links (twice port slot { value = mkDefault 22; } { value = 5432; }))
        (links (twice port slot { value = mkDefault 5432; } { value = 22; }))
      ];
      expected = [
        true
        true
        false
      ];
    };
  };

  # ── THE `raw` ARM OF THE DOCUMENTED SLOT ──
  # It hands a bare value to `link`, which refuses it by name. It must never become a value `link` accepts, nor hide
  # a set's own fields. Each row is read in both module orders. What the arm costs where a set is written: the refined
  # link stays at 73 thunks for an integer and 377 for a record (200 links, Nix 2.35.6).
  flake.tests.refined-link-raw-arm =
    let
      orders = x: y: [
        (links (twice port slot x y))
        (links (twice port slot y x))
      ];
      refused = expr: {
        inherit expr;
        expected = [
          false
          false
        ];
      };
      accepted = expr: {
        inherit expr;
        expected = [
          true
          true
        ];
      };
      # One verdict per slot type: the documented one, then the one without the arm.
      asMergingOnly = verdict: definitions: {
        expr = map (option: links (written port option definitions)) [
          slot
          mergingOnly
        ];
        expected = [
          verdict
          verdict
        ];
      };
    in
    {
      test-a-set-beside-a-bare-value = refused (orders { value = 5432; } 22);
      test-a-set-beside-the-same-bare-value = refused (orders { value = 5432; } 5432);
      test-two-equal-bare-values = refused (orders 5432 5432);
      test-two-unequal-bare-values = refused (orders 5432 22);
      test-a-forced-bare-value-wins-and-is-refused = refused (orders { value = 5432; } (mkForce 5432));
      test-a-bare-value-beside-a-weaker-set-is-refused = refused (
        orders (mkDefault { value = 5432; }) 5432
      );
      test-a-weaker-bare-value-gives-way-to-a-right-set = accepted (
        orders { value = 5432; } (mkDefault 22)
      );
      test-a-weaker-bare-value-does-not-save-a-wrong-set = refused (
        orders { value = 22; } (mkDefault 5432)
      );
      test-a-bare-value-gives-way-to-a-forced-set = accepted (orders (mkForce { value = 5432; }) 22);
      test-a-bare-value-switched-off-is-no-definition = accepted (
        orders { value = 5432; } (mkIf false 22)
      );
      test-an-unknown-field-beside-a-bare-value = refused (
        orders {
          value = 5432;
          vale = 1;
        } 5432
      );
      test-an-unknown-field-beside-a-weaker-bare-value = refused (
        orders {
          value = 5432;
          vale = 1;
        } (mkDefault 5432)
      );
      test-an-unknown-field-in-a-second-module = refused (orders { value = 5432; } { vale = 1; });
      test-a-function-beside-a-set = refused (
        orders { value = 5432; } ({ host, ... }: { value = 5432; })
      );

      test-as-merging-only-absent = asMergingOnly false [ ];
      test-as-merging-only-null = asMergingOnly false [ null ];
      test-as-merging-only-null-beside-a-set = asMergingOnly false [
        null
        { value = 5432; }
      ];
      test-as-merging-only-an-empty-set = asMergingOnly false [ { } ];
      test-as-merging-only-the-slot-switched-off = asMergingOnly false [ (mkIf false { value = 5432; }) ];
      test-as-merging-only-the-value-switched-off = asMergingOnly false [ { value = mkIf false 5432; } ];
      test-as-merging-only-a-set-beside-an-empty-one = asMergingOnly true [
        { value = 5432; }
        { }
      ];
      test-as-merging-only-two-different-values = asMergingOnly false [
        { value = 5432; }
        { value = 5433; }
      ];
      test-as-merging-only-an-unread-field-that-throws = asMergingOnly true [
        { value = 5432; }
        { provides = throw "the tags were read, and the hole asks for none"; }
      ];
      test-as-merging-only-a-value-that-throws = asMergingOnly false [
        { provides = [ "db" ]; }
        { value = throw "the value was read"; }
      ];
      # A capability edge to the same provider reads its tags and leaves its value alone.
      test-a-value-no-edge-reads = {
        expr =
          map
            (
              option:
              let
                keySemantics = vocabulary port // {
                  port = refinedFacet port // {
                    inherit option;
                  };
                };
              in
              links (
                genLink.link { edges."app/wiki".dbcap = "db/postgres"; } [
                  (sourceOf "db" keySemantics [
                    { postgres.port.provides = [ "read" ]; }
                    { postgres.port.value = throw "the value was read"; }
                  ])
                  (sourceOf "app" keySemantics [ { wiki.dbcap.requires = [ "read" ]; } ])
                ]
              )
            )
            [
              slot
              mergingOnly
            ];
        expected = [
          true
          true
        ];
      };
    };

  # ── KNOWN WRONG: ACCEPTED, AND AN ORDINARY OPTION REFUSES ──
  # gen-merge's `verifyValue` answers "fine" for two kinds of type whose option refuses the value: a refined
  # nixpkgs list below a container, and a type that states neither `check` nor `verify`. So such a value passes
  # when no condition reads it. `link` must refuse each of these. A red cell here means that gen-merge now does:
  # move the row to `refined-link-held-refused`.
  flake.tests.refined-link-known-wrong =
    lib.mapAttrs'
      (name: row: {
        name = "test-${name}";
        value = {
          expr = {
            link = links (valued row.type row.value);
            option = serves row.type row.value;
          };
          expected = {
            link = true;
            option = false;
          };
        };
      })
      {
        a-refined-nixpkgs-list-in-a-set = {
          type = always (types.attrsOf (always (lib.types.listOf lib.types.int)));
          value.a = [ "x" ];
        };
        a-type-that-states-no-check = {
          type = always (
            types.mkOptionType {
              name = "lax";
              merge = refuses22;
            }
          );
          value = 22;
        };
      };
  # The same types with a value they admit, so the rows above are about the value.
  flake.tests.refined-link-known-wrong-controls = beside true {
    a-type-that-states-no-check = {
      type = always (
        types.mkOptionType {
          name = "lax";
          merge = refuses22;
        }
      );
      value = 23;
    };
    a-refined-nixpkgs-list-in-a-set = {
      type = always (types.attrsOf (always (lib.types.listOf lib.types.int)));
      value.a = [ 1 ];
    };
  };

  # ── THE DIRECT CALL ──
  flake.tests.refined-link-direct =
    let
      passes = type: value: (builtins.tryEval (genLink.checkRefined "e" type value)).success;
    in
    {
      test-the-base-type-is-judged = {
        expr = map (passes port) [
          5432
          22
          "5432"
        ];
        expected = [
          true
          false
          false
        ];
      };
      test-a-type-that-is-not-refined-is-refused = {
        expr = [
          (passes types.int 5432)
          (passes [ ] 5432)
          (passes null 5432)
        ];
        expected = [
          false
          false
          true
        ];
      };
    };
}
