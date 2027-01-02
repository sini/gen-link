# THE SECOND TEST OUTPUT — cells whose subject is an ERROR MESSAGE, and why they cannot live in
# `flake.tests`.
#
# `link` refuses several different things about a federation, and a caller must act differently on
# each: a declared hole nothing wired is an authoring omission, a reference naming nothing in the
# federation is a coordinate or a missing source. THAT each refuses is a boolean and `tryEval` can
# assert it — and the suite already does, at `link.test-unwired-required-facet-throws` and
# `link.test-absent-edges-target-throws`. WHICH one refused is a claim about the message, and
# `tryEval` returns `{ success, value }` and discards the text, so a pair of booleans is equally
# satisfied by a construction with one refusal in it and a reworded message regresses nothing any
# cell reads. `expectedError` is the assertion for that, and this is where it goes.
#
# ★ WHY A SECOND OUTPUT RATHER THAN A SECOND SUITE. The batch asserter behind `checks.default`
# evaluates `t.expr == t.expected` UNCONDITIONALLY and quantifies over `config.flake.tests` and
# nothing else, so a cell with no `expected` and a throwing `expr` CRASHES that gate rather than
# failing it. Hosting these on `flake.testsError` puts them outside that quantifier while keeping
# them live on the nix-unit path. The split is structural, not conventional: this file is not under
# `./tests`, which is the whole of `testModules`, so nothing about which cells land in which output
# depends on a filter predicate or an ignore convention.
#
#   nix-unit --flake ./ci#tests        # the suites
#   nix-unit --flake ./ci#testsError   # these cells
#
# ★★ `expectedError.msg` IS SEARCHED, NOT WHOLE-MATCHED, so a pattern naming a prefix of the message
# passes against a message that says something else after it — which would make these cells agree
# with the very rewording they exist to catch. Every pattern below is anchored at both ends and
# built by ESCAPING THE LITERAL TEXT rather than by hand: a hand-written pattern is one forgotten
# backslash away from a metacharacter matching something it was meant to spell.
{
  lib,
  genLink,
  genMerge,
  genSchema,
  aspects,
  mkAspectRegistry,
  genPrelude,
  ...
}:
let
  fixtures = import ./tests/_fixtures/link.nix {
    inherit
      genLink
      genMerge
      aspects
      mkAspectRegistry
      ;
  };
  inherit (fixtures)
    linkManifest
    unwiredHoleRefusal
    unknownTargetRefusal
    unresolvedRelatumRefusal
    missingKeySemanticsRefusal
    undeclaredHoleRefusal
    unrecognisedIncludeRefusal
    ;

  includeOrigin = import ./tests/_fixtures/include-origin.nix {
    inherit genLink genMerge aspects;
  };

  inlineOrigin = import ./tests/_fixtures/inline-origin.nix {
    inherit genLink genMerge aspects;
  };

  guardAspects = import ./tests/_fixtures/guard-aspects.nix {
    inherit
      genLink
      genMerge
      aspects
      mkAspectRegistry
      ;
  };
  claims = guardAspects.left // {
    aa = guardAspects.foreign.b;
  };

  # A fixture is the call's data, `{ sources; edges ?; }`: the sources are the subject, the rest the options.
  manifestOf = f: (genLink.link (removeAttrs f [ "sources" ]) f.sources).manifest;

  # The message, pinned to the byte. nixpkgs' metacharacter set is the one the pattern is read under.
  exactly = msg: "^" + lib.escapeRegex msg + "$";
  # gen-prelude's refusal text, composed with this library's own literal door, field and accepted
  # set: every assertion kept, none of gen-prelude's wording copied.
  inherit (genPrelude) refusals;

  # ── `rewrite.originStamp`'s DANGLING-INCLUDES REFUSAL ──
  # Same fixture as `ci/tests/rewrite.nix`'s `regDangling`/`normDangling`/`stampedDangling` — an
  # inline includes entry with no key and no keyRef, which gen-aspects' module system synthesizes a
  # key for regardless of what the author wrote ("orphan/includes/0"). That file's cells assert
  # THAT it refuses (`tryEval` — a boolean, and `tryEval` discards the thrown text, same reason as
  # every other guard on this page); this one asserts WHICH entry the message names.
  regDangling = mkAspectRegistry {
    keySemantics.nixos = {
      category = "class";
    };
    modules = [
      {
        config.aspects.orphan = {
          nixos = { };
          includes = [ { } ];
        };
      }
    ];
  };
  normDangling = genLink.normalize regDangling.config.aspects;
  stampedDangling = genLink.originStamp { } [ "x" ] normDangling;

  # The engine's own text, transcribed rather than composed here (same convention as
  # `unresolvedRelatumRefusal` above) — `lib/rewrite.nix`'s `relabelFn` is where this is specified.
  danglingIncludesRefusal =
    origin: k:
    "gen-link.rewrite: an includes entry in origin '${origin}' names '${k}', which is not a key in this source's registry (check the includes entry naming it, or that a node with this key exists)";

  # A BARE-STRING includes entry naming no sibling key: same fixture as
  # `ci/tests/rewrite.nix`'s `regBareStringDangling`. A bare string is an identifier, so it resolves
  # through `prelude.identifierOf` and is refused there, naming the string AS WRITTEN and the door called.
  regBareStringDangling = mkAspectRegistry {
    keySemantics.nixos = {
      category = "class";
    };
    modules = [
      {
        config.aspects.orphanstr = {
          nixos = { };
          includes = [ "no-such-sibling" ];
        };
      }
    ];
  };
  normBareStringDangling = genLink.normalize regBareStringDangling.config.aspects;
  stampedBareStringDangling = genLink.originStamp { } [ "x" ] normBareStringDangling;

  # prelude.identifierOf's identifier-arm refusal, named by the door the caller invoked.
  unresolvedIdentifierRefusal = refusals.unknownReference;

  # A requirer demanding a tag its filler does not provide: the contract refusal `link` reaches.
  underProvided = {
    sources = [
      (fixtures.srcOf [ "a" ] fixtures.provider)
      (fixtures.srcOf [ "b" ] {
        apps.app = {
          nixos = { };
          dbreq.requires = [ "admin" ];
        };
      })
    ];
    edges."b/apps/app".dbreq = "a/apps/media/pg";
  };
in
{
  config.flake.testsError.include-origin = {
    test-unregistered = {
      expr = includeOrigin.target includeOrigin.missing;
      expectedError.msg = exactly ''gen-link.link: aspect 'left/user' includes 'b' by value, but no registered source claims its declared identity. Register its source or use `keyRef "<origin>/<aspect>"` to select a registered target.'';
    };
    test-ambiguous = {
      expr = includeOrigin.target includeOrigin.ambiguous;
      expectedError.msg = exactly ''gen-link.link: aspect 'left/user' includes 'b' by value, but sources 'base', 'other' claim its declared identity. Use `keyRef "<origin>/<aspect>"` to select a registered target.'';
    };
  };

  config.flake.testsError.inline-origin = {
    test-brackets-remain-a-declared-key = {
      expr = (builtins.head inlineOrigin.inlineEdges.unregistered).to;
      expectedError.msg = exactly ''gen-link.link: aspect 'corpus/body' includes '[x]' by value, but no registered source claims its declared identity. Register its source or use `keyRef "<origin>/<aspect>"` to select a registered target.'';
    };
    test-inline-target-preserves-existing-refusal = {
      expr = (builtins.head inlineOrigin.inlineEdges.record).to;
      expectedError.msg =
        "^"
        + lib.escapeRegex "gen-link.rewrite: an includes entry in origin 'corpus' names 'body/includes/";
    };
  };

  # An unknown root argument is refused by name before `forced` resolves anything, so the throwing
  # `src` is never reached.
  config.flake.testsError.root-entry.test-an-unknown-root-argument-is-refused-by-name-before-any-dependency =
    {
      expr = builtins.deepSeq (import ../default.nix {
        prelude = genPrelude;
        src = _: throw "tests-error rootPlanted: a dependency was resolved before the check";
        bogus = 1;
      }) true;
      expectedError.msg =
        "^"
        + genPrelude.escapeRegex (
          genPrelude.refusals.unknownOption "gen-link" (builtins.attrNames (
            builtins.functionArgs (import ../default.nix)
          )) "bogus"
        )
        + "$";
    };

  config.flake.testsError.link-refusals = {
    # ── THE COMPLETENESS GUARD, BY ITS OWN TEXT ──
    # `b/apps/app` declares a `dbreq` hole and no `edges` entry names it. Reaching every merged
    # requirer rather than only the ones `edges` mentions is the whole point of this guard: a
    # requirer nothing wires is exactly the one an edges-driven walk cannot see, and without the
    # guard `link` returns a manifest that is silently short of an edge.
    test-an-unwired-hole-names-the-aspect-the-facet-and-the-repair = {
      expr = linkManifest { };
      expectedError = {
        type = "ThrownError";
        msg = exactly (unwiredHoleRefusal "b/apps/app" [ "dbreq" ]);
      };
    };

    # ── THE MEMBERSHIP GUARD, BY ITS OWN TEXT ──
    # The filler names a coordinate the merged federation does not carry. The message names the
    # reference AS WRITTEN as well as what it resolved to, so a reader who mistyped an origin sees
    # their own string back rather than only a value they cannot reverse.
    test-a-filler-outside-the-federation-names-the-reference = {
      expr = linkManifest {
        edges."b/apps/app".dbreq = "a/nonexistent";
      };
      expectedError = {
        type = "ThrownError";
        msg = exactly (unknownTargetRefusal "edges filler 'a/nonexistent'" "a/nonexistent");
      };
    };

    # ── THE VOCABULARY GUARD, BY ITS OWN TEXT ──
    # ★ AND IT IS WHY THIS CELL IS HERE RATHER THAN AS A BOOLEAN. The federation above and this one
    # differ only in whether the requirer's source entry carries `keySemantics`, and BOTH refuse — so
    # a pair of booleans is equally satisfied by a construction that answers the unwired-hole refusal
    # to both. What says the omission was SEEN rather than silently read as "declares no facets" is
    # that the message names the ORIGIN and spells the explicit empty declaration. The cell above,
    # over the same requirer WITH its vocabulary, is the control: it names the aspect and the facet.
    test-a-source-without-keysemantics-names-the-origin-and-the-repair = {
      expr = (genLink.link { } fixtures.sourcesMissingKs).manifest;
      expectedError = {
        type = "ThrownError";
        msg = exactly (missingKeySemanticsRefusal "b");
      };
    };

    # ── THE EDGES-SITE GUARD, BY ITS OWN TEXT ──
    # A filling naming a facet no source declares. The message names the entry AS WRITTEN and lists
    # the holes that ARE declared, so a misspelling is read beside the name it missed — a boolean
    # cannot tell this refusal from the membership one, and `notAFacet` resolves to a filler that IS
    # in the federation, so the membership guard is not what fires.
    test-a-filling-naming-no-declared-hole-names-the-entry-and-the-declared-holes = {
      expr = manifestOf fixtures.undeclaredFilling;
      expectedError = {
        type = "ThrownError";
        msg = exactly (undeclaredHoleRefusal "b/apps/app" "b/apps/app" "notAFacet" [ "dbreq" ]);
      };
    };
  };

  # ── THE ILL-FOUNDED INSTANTIATION, WHICH USED TO MINT IN SILENCE ──
  # Both cases below produced a well-formed `aspect` identity with no throw, no refusal and no
  # diagnostic. Under ADR-0016 ruling 7 a relatum must be a node minted in a STRICTLY EARLIER pass;
  # the first relates a node to itself and the second relates two nodes mutually, and neither has a
  # stratum between them. The class is no longer detected here — it is INEXPRESSIBLE, because the
  # frozen set a relatum resolves against holds strictly earlier passes only and nothing may seed it.
  #
  # ★ THE MESSAGE IS THE REASON THE CELLS ARE HERE RATHER THAN AS BOOLEANS. What the migration buys
  # over the arm that kept content-addresses as vertex names is that the refusal NAMES A REFERENCE A
  # READER CAN READ. Under that arm this same message would name a 64-hex digest and a reader would
  # need a reverse lookup the system does not provide. A boolean cell cannot tell the two apart.
  config.flake.testsError.minting-refusals = {
    test-a-node-filling-its-own-hole-refuses-by-name = {
      expr = manifestOf fixtures.selfFilling;
      expectedError = {
        type = "ThrownError";
        msg = "^" + lib.escapeRegex (unresolvedRelatumRefusal "b/apps/app" "dbreq" "aspect" 0);
      };
    };
    # Within a pass there is no order, so the members of a cycle are ordered by their own declared
    # strings rather than by the order `edges` was written in — which is what makes the refusal a
    # property of the program instead of of its presentation.
    test-a-filling-cycle-refuses-by-name = {
      expr = manifestOf fixtures.cycle;
      expectedError = {
        type = "ThrownError";
        msg = "^" + lib.escapeRegex (unresolvedRelatumRefusal "b/nb" "dbreq" "aspect" 0);
      };
    };
  };

  # ── THE DANGLING INCLUDES ENTRY, BY ITS OWN TEXT ──
  # `ci/tests/rewrite.nix`'s `test-dangling-includes-refuses-by-name` is the boolean half of this
  # claim; this is the half that says WHICH entry the refusal names. An inline entry is an anonymous
  # declaration: its key is `orphan/includes/` and its declaration address, here an
  # anonymous module's `a:<i>` anchor and the option path to the list position. The cell reads the
  # sentence, the owner and that address's shape, never the module index (gen-aspects' to number) and
  # never a store path, which no anonymous module's anchor carries.
  config.flake.testsError.rewrite-refusals = {
    test-dangling-includes-message-names-the-entry = {
      expr = stampedDangling.graph.nodes;
      expectedError = {
        type = "ThrownError";
        msg =
          let
            parts = lib.splitString "@ENTRY@" (danglingIncludesRefusal "x" "@ENTRY@");
          in
          "^"
          + lib.escapeRegex (builtins.head parts)
          + lib.escapeRegex "orphan/includes/[\"a:"
          + "[0-9]+"
          + lib.escapeRegex "\",\"aspects\",\"orphan\",\"includes\",0]"
          + lib.escapeRegex (builtins.elemAt parts 1)
          + "$";
      };
    };
    # `ci/tests/rewrite.nix`'s `test-barestring-dangling-refuses-by-name` is the boolean half; this
    # is the half that says the message names the bare string exactly as written, not a synthesized
    # key — the tell that a bare-string includes entry is a REFERENCE, not content.
    test-barestring-dangling-message-names-the-entry = {
      expr = stampedBareStringDangling.graph.nodes;
      expectedError = {
        type = "ThrownError";
        msg = exactly (unresolvedIdentifierRefusal "gen-link.normalize" "no-such-sibling");
      };
    };
    # The same entry reached through `link` names `link`, the door the caller invoked (R6).
    test-barestring-dangling-through-link-names-link = {
      expr =
        (genLink.link { } [
          {
            registry = regBareStringDangling.config.aspects;
            keySemantics = { };
            origin = [ "x" ];
          }
        ]).manifest;
      expectedError = {
        type = "ThrownError";
        msg = exactly (unresolvedIdentifierRefusal "gen-link.link" "no-such-sibling");
      };
    };
  };

  # ── AN INCLUDES ENTRY OF NO RECOGNISED SHAPE, BY ITS OWN TEXT ──
  # `ci/tests/normalize.nix`'s `test-an-unrecognised-include-is-refused` is the boolean half.
  config.flake.testsError.include-shape-refusals =
    let
      refused = door: registry: got: repair: {
        expr =
          if door == "gen-link.link" then
            (genLink.link { } [
              {
                inherit registry;
                keySemantics = { };
              }
            ]).graph.edges
          else
            (genLink.normalize registry).edges;
        expectedError = {
          type = "ThrownError";
          msg = exactly (unrecognisedIncludeRefusal door "user" got repair);
        };
      };
      hand = include: refused "gen-link.link" (fixtures.handRegistry include);
    in
    {
      test-a-number = hand 42 "of type int at position 0" "";
      test-a-function = hand (x: x) "of type lambda at position 0" "";
      test-a-set-with-no-key = hand { nixos = { }; } "that is a set with no `key` at position 0" "";
      test-a-path-in-a-typed-registry-names-the-repair =
        refused "gen-link.link" (fixtures.typedRegistry ./tests-error.nix) "of type path at position 0"
          "; a path is not read: define what it holds as a named aspect, and include that aspect by its name";
      test-null-in-a-typed-registry =
        refused "gen-link.link" (fixtures.typedRegistry null) "of type null at position 0"
          "";
      test-through-normalize-names-normalize =
        refused "gen-link.normalize" (fixtures.handRegistry 42) "of type int at position 0"
          "";
      # After one entry of each recognised shape, and before a second that is refused.
      test-the-first-refused-entry-names-its-position =
        let
          registry = fixtures.handRegistry null;
        in
        refused "gen-link.link" {
          user = registry.user // {
            includes = [
              (aspects.keyRef "y/apps/media/pg")
              "user"
              registry.user
              (fixtures.guard { })
              42
              null
            ];
          };
        } "of type int at position 4" "";
      # After every recognised shape (including a guard whose condition and body throw) and before a
      # later throwing entry: the scan stops at position 4 without forcing position 5 or the guard.
      test-the-first-refused-entry-stops-before-a-later-throwing-entry =
        let
          registry = fixtures.handRegistry null;
          unopenedGuard = aspects.guard (throw "guard condition must stay unread") (
            throw "guard body must stay unread"
          );
        in
        refused "gen-link.link" {
          user = registry.user // {
            includes = [
              (aspects.keyRef "y/apps/media/pg")
              "user"
              registry.user
              unopenedGuard
              42
              (throw "later include must stay unread")
            ];
          };
        } "of type int at position 4" "";
      test-the-first-refused-entry-through-normalize-stops-before-a-later-throwing-entry =
        let
          registry = fixtures.handRegistry null;
          unopenedGuard = aspects.guard (throw "guard condition must stay unread") (
            throw "guard body must stay unread"
          );
        in
        refused "gen-link.normalize" {
          user = registry.user // {
            includes = [
              (aspects.keyRef "y/apps/media/pg")
              "user"
              registry.user
              unopenedGuard
              42
              (throw "later include must stay unread")
            ];
          };
        } "of type int at position 4" "";
    };

  # The doors' refusals, message pinned on the real path, and the
  # refusals `link` reaches named as `gen-link.link` (R6).
  config.flake.testsError.doors =
    let
      thrown = expr: msg: {
        inherit expr;
        expectedError = {
          type = "ThrownError";
          msg = exactly msg;
        };
      };
      missing =
        door: field: required:
        refusals.missingField door required field;
      unknown = door: accepted: refusals.unknownOption door accepted "notAnOption";
      stamp = {
        normalized = normBareStringDangling;
        origin = [ "x" ];
      };
      row = {
        kind = "hole";
        from = "a/x";
        fromKind = "aspect";
        to = "b/y";
        toKind = "aspect";
      };
      src = builtins.head fixtures.sources;
    in
    {
      # `checkCapability` and `checkRefined` are positional, so a missing operand is
      # structural arity and carries no golden; the capability refusal itself still names the door.
      test-check-capability-refusal-names-the-door =
        thrown (genLink.checkCapability "e" [ "admin" ] [ "read" ])
          "gen-link.checkCapability: edge 'e' fails capability — provider missing required tag(s): admin (provides: read)";
      # The options steps (`originStamp`, `entry`, `link`): an unknown option is refused naming the
      # door and its accepted options, and the old one-record shape is refused by its first field.
      test-origin-stamp-unknown = thrown (genLink.originStamp { notAnOption = 1; }) (
        unknown "gen-link.originStamp" [ "alias" ]
      );
      test-origin-stamp-old-one-record-shape = thrown (genLink.originStamp stamp) (
        refusals.unknownOption "gen-link.originStamp" [ "alias" ] "normalized"
      );
      test-origin-stamp-bad-origin = thrown (genLink.originStamp { } "x"
        normBareStringDangling
      ) "gen-link.originStamp: got string, expected an origin (a list of strings)";
      test-entry-unknown = thrown (genLink.entry { notAnOption = 1; }) (
        unknown "gen-link.entry" [ "via" ]
      );
      # `entry`'s record step: a missing field is refused by name at its application, and `via` given
      # on the record rather than the options is refused by name (`optionsStep`, G10).
      test-entry-record-missing = thrown (genLink.entry { } (removeAttrs row [ "toKind" ])) (
        missing "gen-link.entry" "toKind" [
          "kind"
          "from"
          "fromKind"
          "to"
          "toKind"
        ]
      );
      test-entry-option-on-the-record = thrown (genLink.entry { } (row // { via = "dbreq"; })) (
        refusals.guardedField "gen-link.entry" "gen-link.entry" "via"
      );
      test-link-unknown = thrown (genLink.link { notAnOption = 1; }) (
        unknown "gen-link.link" [ "edges" ]
      );
      test-link-old-one-record-shape = thrown (genLink.link { sources = [ ]; }) (
        refusals.unknownOption "gen-link.link" [ "edges" ] "sources"
      );
      # `link`'s option `wire` is renamed `edges` and carries no
      # alias, so the old name is refused by name like any other unknown option.
      test-link-renamed-option-wire-is-refused-by-name = thrown (genLink.link { wire = { }; }) (
        refusals.unknownOption "gen-link.link" [ "edges" ] "wire"
      );
      test-link-source-unknown = thrown (genLink.link { } [ (src // { notAnOption = 1; }) ]) (
        unknown "gen-link.link (a source)" [
          "registry"
          "origin"
          "alias"
          "keySemantics"
        ]
      );
      test-link-source-bad-origin = thrown (genLink.link { } [
        (src // { origin = "a"; })
      ]) "gen-link.link: got string, expected an origin (a list of strings)";
      # B2 (b): a declaration handed to `edges` is refused by `link`, not by `keyRef` beneath it.
      test-edges-declaration-refused-as-link =
        thrown
          (linkManifest {
            edges."b/apps/app".dbreq = src.registry.apps.media.pg;
          })
          "gen-link.link: edges filler at 'b/apps/app.dbreq' is a declaration; an edges filler is an identifier: an origin-qualified reference string (\"<origin>/<path>\") or { origin; path; }";
      # R6: the capability refusal `link` reaches names `link`, the door the caller invoked.
      test-link-reached-capability-names-link = thrown (manifestOf underProvided) "gen-link.link: edge 'b/apps/app#dbreq <- a/apps/media/pg' fails capability — provider missing required tag(s): admin (provides: read, write)";

      # keyRef's own malformed-reference-string refusal, reached
      # through an `edges` KEY, named `gen-link.link` (R6) rather than `gen-aspects.keyRef` beneath it.
      test-link-malformed-edges-key-names-link =
        thrown (linkManifest { edges."///".dbreq = "a/apps/media/pg"; })
          "gen-link.link: got the string \"///\", which has no non-empty segment, expected a reference: an origin-qualified string (\"<origin>/<path>\") or { path; origin ? [ ]; }, each a \"/\"-joined string or a list of strings";

      # The SAME capability refusal as
      # `test-link-reached-capability-names-link`, over the SAME edge, but with the filler written as
      # a structured `{ origin; path; }` rather than a string. Before the fix this aborted uncatchably
      # inside `"${filler}"` (edgeName's string interpolation, forced only on this failing path) —
      # never reaching the throw below at all; the identical message on both forms is what shows the
      # structured filler now resolves to the same identifier `edgeName` names for the string form.
      test-link-structured-filler-reaches-capability-refusal =
        thrown
          (manifestOf (
            underProvided
            // {
              edges."b/apps/app".dbreq = {
                origin = [ "a" ];
                path = [
                  "apps"
                  "media"
                  "pg"
                ];
              };
            }
          ))
          "gen-link.link: edge 'b/apps/app#dbreq <- a/apps/media/pg' fails capability — provider missing required tag(s): admin (provides: read, write)";

      # A non-list `sources` aborted inside `map` before the fix.
      test-link-non-list-sources-names-link = thrown (genLink.link { }
        "not-a-list"
      ) "gen-link.link: 'sources' is string, expected a list";

      # A non-set `edges.<requirerRef>` aborted inside `mapAttrs`
      # before the fix.
      test-link-non-set-edges-entry-names-link =
        thrown
          (genLink.link {
            edges = {
              "b/apps/app" = "not-a-set";
            };
          } fixtures.sources).manifest
          "gen-link.link: edges entry 'b/apps/app' is string, expected a set of { <facet> = <filler>; }";
    };

  # ── AN `alias` THAT LOSES AN ASPECT OR NAMES NONE ──
  # `ci/tests/alias.nix` asserts that these refuse; the text here says which refusal answered.
  config.flake.testsError.alias-refusals =
    let
      tagged = tag: {
        nixos = { };
        dbcap.provides = [ tag ];
      };
      two = {
        one = tagged "one";
        two = tagged "two";
      };
      viaLink = tree: alias: {
        door = "gen-link.link";
        expr =
          builtins.attrNames
            (genLink.link { } [ (fixtures.srcOf [ "a" ] tree // { inherit alias; }) ]).nodes;
      };
      viaStamp = tree: alias: {
        door = "gen-link.originStamp";
        expr =
          builtins.attrNames
            (genLink.originStamp { inherit alias; } [ "a" ] (
              genLink.normalize (fixtures.srcOf [ "a" ] tree).registry
            )).idToNode;
      };
      refusedAs = msg: call: {
        inherit (call) expr;
        expectedError = {
          type = "ThrownError";
          msg = exactly "${call.door}: in the source at origin 'a', ${msg}";
        };
      };
      collided =
        what:
        refusedAs "${what}. A name holds one aspect: alias to a free path, or alias the occupant away as well (a swap is allowed).";
      undefinedKeys =
        keys: defined:
        refusedAs "'alias' names ${keys}, which this source does not define (it defines: ${defined})";
      notASet =
        type:
        refusedAs "'alias' is ${type}, expected a set of { <key> = <new path>; }, or null for no renames";
      onto = {
        one = "two";
      };
      misspelt = {
        on = "three";
      };
    in
    {
      test-link-collision = collided "aspects 'one', 'two' would all be named 'a/two'" (viaLink two onto);
      test-origin-stamp-collision = collided "aspects 'one', 'two' would all be named 'a/two'" (
        viaStamp two onto
      );
      test-a-collision-names-the-identifier-not-the-spelling =
        collided "aspects 'one', 'two' would all be named 'a/two'"
          (viaLink two { one = "/two"; });
      test-an-escaped-collision-names-the-occupants-key =
        collided "aspects 'a%25', 'one' would all be named 'a/a%25'"
          (
            viaLink {
              one = tagged "one";
              "a%" = tagged "percent";
            } { one = "a%"; }
          );
      test-every-collision-is-named =
        collided
          "aspects 'four', 'three' would all be named 'a/four'; aspects 'one', 'two' would all be named 'a/two'"
          (
            viaLink
              (
                two
                // {
                  three = tagged "three";
                  four = tagged "four";
                }
              )
              {
                one = "two";
                three = "four";
              }
          );
      # Reached with no alias, by a hand-joined registry that files one aspect under two keys.
      test-one-aspect-under-two-keys-names-both-keys =
        collided "aspects 'one', 'other' would all be named 'a/one'"
          {
            door = "gen-link.link";
            expr =
              let
                s = fixtures.srcOf [ "a" ] { one = tagged "one"; };
              in
              builtins.attrNames
                (genLink.link { } [
                  (
                    s
                    // {
                      registry = s.registry // {
                        again = s.registry.one // {
                          key = "other";
                        };
                      };
                    }
                  )
                ]).nodes;
          };
      test-link-unknown-key = undefinedKeys "'on'" "'one', 'two'" (viaLink two misspelt);
      test-origin-stamp-unknown-key = undefinedKeys "'on'" "'one', 'two'" (viaStamp two misspelt);
      test-every-unknown-key-is-named = undefinedKeys "'on', 'tow'" "'one', 'two'" (
        viaLink two {
          on = "three";
          tow = "four";
        }
      );
      # A misspelt key changes which names are taken, so no collision is reported beside one.
      test-an-unknown-key-is-reported-alone = undefinedKeys "'on'" "'one', 'two'" (
        viaLink two {
          on = "x";
          one = "two";
        }
      );
      test-link-alias-string = notASet "string" (viaLink two "one");
      test-link-alias-list = notASet "list" (viaLink two [ ]);
      test-origin-stamp-alias-string = notASet "string" (viaStamp two "one");
      test-origin-stamp-alias-list = notASet "list" (viaStamp two [ ]);
    };

  # ── TWO SOURCES AT ONE ORIGIN ──
  # `ci/tests/origins.nix` asserts that these refuse; the text here says which refusal answered. Each
  # call is forced with `seq` alone, so a refusal that waited for a field would not be seen.
  config.flake.testsError.origin-sharing-refusals =
    let
      dead = o: {
        registry = throw "tests-error: a registry was read before the origins were compared";
        keySemantics = throw "tests-error: a vocabulary was read before the origins were compared";
        origin = o;
      };
      web = fixtures.srcOf [ "x" ] { web.nixos = { }; };
      stamp = o: tree: genLink.originStamp { } o (genLink.normalize (fixtures.srcOf o tree).registry);
      unread = {
        graph = throw "tests-error: a graph was read before the names were compared";
        idToNode."x/a" = throw "tests-error: a node was read before the names were compared";
      };
      refused = call: msg: {
        expr = builtins.seq call null;
        expectedError = {
          type = "ThrownError";
          msg = exactly msg;
        };
      };
      shared =
        what:
        "gen-link.link: ${what}. gen-link cannot tell one source reached twice from two different ones. If it is one source, keep one entry; if they differ, give each its own `origin`, or merge the contributors' modules into one registry and link that.";
      selfOn =
        which:
        "gen-link.link: origin [ \"self\" ] on ${which}. `self` is how a reference names the importer: write `origin = [ ]` for the importer's own source, or give an external source an origin of its own.";
      overlapping =
        what:
        "gen-link.disjointUnion: ${what}. If one subgraph was passed twice, pass it once; if they differ, stamp each at its own origin.";
    in
    {
      test-every-shared-origin-is-named-and-no-registry-read =
        refused
          (genLink.link { } [
            (dead [ "x" ])
            (dead [ ])
            (dead [ "x" ])
            (removeAttrs (dead [ ]) [ "origin" ])
            (dead [
              "a"
              "b"
            ])
          ])
          (
            shared "sources 2, 4 share origin 'self' (the importer's: `[ ]`, or no `origin`); sources 1, 3 share origin 'x'"
          );
      test-a-shared-origin-precedes-alias-vocabulary-and-edges = refused (genLink.link { edges = 3; } [
        (web // { alias = 3; })
        (removeAttrs web [ "keySemantics" ])
      ]) (shared "sources 1, 2 share origin 'x'");
      test-an-origin-spelt-self-precedes-a-shared-one = refused (genLink.link { } [
        (dead [ "x" ])
        (dead [ "self" ])
        (dead [ "x" ])
      ]) (selfOn "source 2");
      test-every-origin-spelt-self-is-named = refused (genLink.link { } [
        (dead [ "self" ])
        (dead [ "self" ])
      ]) (selfOn "sources 1, 2");
      test-a-malformed-origin-precedes-a-shared-one = refused (genLink.link { } [
        (dead [ "x" ])
        (dead [ "x" ])
        (dead "x")
      ]) "gen-link.link: got string, expected an origin (a list of strings)";
      test-disjoint-union-names-every-overlap =
        refused
          (genLink.disjointUnion [
            (stamp [ "x" ] { apps.a.nixos = { }; })
            (stamp [ "y" ] { b.nixos = { }; })
            (stamp [ "x" ] { apps.a.nixos = { }; })
            (stamp [ "y" ] { b.nixos = { }; })
          ])
          (
            overlapping "subgraphs 1, 3 share origin 'x' and overlap on 'x/apps', 'x/apps/a'; subgraphs 2, 4 share origin 'y' and overlap on 'y/b'"
          );
      test-disjoint-union-reads-no-node = refused (genLink.disjointUnion [
        unread
        unread
      ]) (overlapping "subgraphs 1, 2 share origin 'x' and overlap on 'x/a'");
    };

  # ── AN ORIGIN THAT IS NOT A LIST OF STRINGS ──
  # Each aborted inside `concatStringsSep` before the guard (`cannot coerce a set to a string`).
  config.flake.testsError.origin-refusals =
    let
      cell = who: origin: got: {
        expr = genLink.${who} origin;
        expectedError = {
          type = "ThrownError";
          msg = exactly "gen-link.${who}: got ${got}, expected an origin (a list of strings)";
        };
      };
    in
    {
      test-origin-label-set = cell "originLabel" { name = "y"; } "set";
      test-origin-label-list-of-set = cell "originLabel" [ { name = "y"; } ] "list holding a non-string";
      test-render-origin-set = cell "renderOrigin" { name = "y"; } "set";
      test-render-origin-string = cell "renderOrigin" "y" "string";
    };

  # ── THE REFINED CONTRACT, BY ITS OWN TEXTS ──
  # `ci/tests/refined-link.nix` holds which values `link` admits. These cells hold what it says to a provider
  # it refuses: a value the type rejects, no value at all, and a value that waits for a context are three
  # texts, because their author does three different things about them.
  config.flake.testsError.refined-refusals =
    let
      inherit
        (import ./tests/_fixtures/refined.nix {
          inherit
            genLink
            genMerge
            genSchema
            aspects
            mkAspectRegistry
            ;
        })
        capability
        rawSlot
        refinedFacet
        sourceOf
        ;
      inherit (genMerge)
        types
        mkIf
        mkDefault
        mkForce
        ;
      refinedOver =
        base: check: message:
        refinedFacet (genSchema.refined base { inherit check message; });
      keySemantics = {
        nixos.category = "class";
        dbcap = capability;
        dbPort = refinedOver types.int (port: port >= 1024) "the database port must be 1024 or higher";
        dbSocket = refinedOver types.str (
          s: builtins.substring 0 1 s == "/"
        ) "the socket must be an absolute path";
        # The mistake is the condition's: `builtins.match` answers a list.
        dbName = refinedOver types.str (
          s: builtins.match "[a-z]+" s
        ) "the database name must be lower case";
        maybePort = refinedOver (types.nullOr types.int) (_: true) "never shown";
        misspelt = refinedOver types.int (_: true) "never shown" // {
          contract = "refine";
        };
        bare = refinedFacet types.int;
        textPorts = refinedOver (types.attrsOf textPort) (_: true) "never shown";
        textPortList = refinedOver (types.listOf textPort) (_: true) "never shown";
        picky = refinedOver (types.mkOptionType {
          name = "picky";
          check = builtins.isInt;
          merge =
            _: definitions:
            if (builtins.head definitions).value == 22 then
              throw "22 is refused while merging"
            else
              (builtins.head definitions).value;
        }) (_: true) "never shown";
      };
      # Text that becomes a port while merging, and is then refused as 22.
      textPort = genSchema.refined (lib.types.coercedTo lib.types.str lib.toInt lib.types.int) {
        check = port: port != 22;
        message = "port 22 is taken";
      };
      # The base type's own merge refuses, and its text is lost to `tryEval`, so the refusal names the type.
      mergeRefuses =
        facet: type: found:
        "${judged facet} fails refinement — expected ${type}, found ${found}: `<value>': reading it as type `${type}' threw, so that type's own merge refused it or a part of it throws; an option of that type shows the thrown text";
      refusal =
        {
          facet,
          provider,
          requires ? [ ],
          vocabulary ? keySemantics,
          # what further modules define for `db/postgres`
          more ? [ ],
        }:
        msg: {
          expr =
            (genLink.link { edges."app/wiki".${facet} = "db/postgres"; } [
              (sourceOf "db" vocabulary (map (postgres: { inherit postgres; }) ([ provider ] ++ more)))
              (sourceOf "app" vocabulary [ { wiki.${facet} = { inherit requires; }; } ])
            ]).manifest;
          expectedError = {
            type = "ThrownError";
            msg = exactly "gen-link.link: ${msg}";
          };
        };
      # A switched-off field has no definition under the documented slot type, whose own text says so. This one is
      # `link`'s, for a slot declared `raw`.
      onRaw = lib.mapAttrs (
        _: entry: entry // lib.optionalAttrs (entry ? option) { option = rawSlot; }
      ) keySemantics;
      judged = facet: "edge 'app/wiki#${facet} <- db/postgres.${facet}.value'";
      offersNone =
        facet:
        "edge 'app/wiki#${facet} <- db/postgres' has no value to check — 'db/postgres' offers none at `${facet}`:";
    in
    {
      test-a-port-out-of-range =
        refusal
          {
            facet = "dbPort";
            provider.dbPort.value = 543;
          }
          "${judged "dbPort"} fails refinement — expected int, found 543: the database port must be 1024 or higher";
      test-a-relative-socket =
        refusal
          {
            facet = "dbSocket";
            provider.dbSocket.value = "run/postgresql";
          }
          "${judged "dbSocket"} fails refinement — expected string, found the string \"run/postgresql\": the socket must be an absolute path";
      test-text-for-a-port =
        refusal
          {
            facet = "dbPort";
            provider.dbPort.value = "5432";
          }
          "${judged "dbPort"} fails refinement — expected int, found the string \"5432\": ${genMerge.verifyValue types.int "5432"}";
      test-a-condition-that-answers-a-list =
        refusal
          {
            facet = "dbName";
            provider.dbName.value = "wiki";
          }
          "${judged "dbName"} fails refinement — expected string, found the string \"wiki\": the condition \"the database name must be lower case\" answered a value of type list, not true or false";
      test-a-value-that-waits-for-a-host =
        refusal
          {
            facet = "dbPort";
            provider.dbPort.value = { host, ... }: if host == "laptop" then 5433 else 5432;
          }
          "${judged "dbPort"} is undecided at the link — expected int, found a function, which waits for a context; write a plain value";
      test-a-slot-that-waits-for-a-host =
        refusal
          {
            facet = "dbPort";
            provider.dbPort = { host, ... }: { value = if host == "laptop" then 5433 else 5432; };
          }
          "${offersNone "dbPort"} what it sets there depends on a context, so it is undecided at the link; write a plain value";
      test-nothing-set = refusal {
        facet = "dbPort";
        provider.nixos.services.postgresql.enable = true;
      } "${offersNone "dbPort"} it sets nothing there";
      test-a-misspelt-field = refusal {
        facet = "dbPort";
        provider.dbPort.port = 5432;
      } "${offersNone "dbPort"} it sets no `value` (it sets: port)";
      test-an-unknown-field-beside-the-value =
        refusal
          {
            facet = "dbPort";
            provider.dbPort = {
              value = 5432;
              port = 5432;
            };
          }
          "${offersNone "dbPort"} it sets `port`, and a slot holds only `value`, `provides` and `requires`; if the whole set is the value, write `dbPort.value = { … }`";
      test-a-bare-value = refusal {
        facet = "dbPort";
        provider.dbPort = 5432;
      } "${offersNone "dbPort"} it sets a bare int; write `dbPort.value = …`";
      test-a-bare-text = refusal {
        facet = "dbPort";
        provider.dbPort = "5432";
      } "${offersNone "dbPort"} it sets a bare string; write `dbPort.value = …`";
      test-a-bare-list = refusal {
        facet = "dbPort";
        provider.dbPort = [ 5432 ];
      } "${offersNone "dbPort"} it sets a bare list; write `dbPort.value = …`";
      test-a-bare-package = refusal {
        facet = "dbPort";
        provider.dbPort = derivation {
          name = "tool";
          system = "x86_64-linux";
          builder = "/bin/sh";
        };
      } "${offersNone "dbPort"} it sets a bare package; write `dbPort.value = …`";
      test-a-forced-bare-value-beside-a-set = refusal {
        facet = "dbPort";
        provider.dbPort.value = 5432;
        more = [ { dbPort = mkForce 5432; } ];
      } "${offersNone "dbPort"} it sets a bare int; write `dbPort.value = …`";
      test-an-unknown-field-in-a-second-module =
        refusal
          {
            facet = "dbPort";
            provider.dbPort.value = 5432;
            more = [ { dbPort.vale = 1; } ];
          }
          "${offersNone "dbPort"} it sets `vale`, and a slot holds only `value`, `provides` and `requires`; if the whole set is the value, write `dbPort.value = { … }`";
      test-an-unknown-field-beside-a-weaker-bare-value =
        refusal
          {
            facet = "dbPort";
            provider.dbPort = {
              value = 5432;
              vale = 1;
            };
            more = [ { dbPort = mkDefault 5432; } ];
          }
          "${offersNone "dbPort"} it sets `vale`, and a slot holds only `value`, `provides` and `requires`; if the whole set is the value, write `dbPort.value = { … }`";
      test-a-value-switched-off = refusal {
        facet = "maybePort";
        vocabulary = onRaw;
        provider.maybePort.value = mkIf false 5432;
      } "${judged "maybePort"} has no value to check: nothing is set: every definition is switched off";
      test-a-missing-tag =
        refusal
          {
            facet = "dbPort";
            requires = [ "admin" ];
            provider = {
              dbPort.value = 5432;
              dbcap.provides = [ "read" ];
            };
          }
          "edge 'app/wiki#dbPort <- db/postgres' fails capability — provider missing required tag(s): admin (provides: read)";
      test-a-requires-that-is-not-a-list = refusal {
        facet = "dbPort";
        requires = "admin";
        provider.dbPort.value = 5432;
      } "'app/wiki.dbPort.requires' is string, expected a list of tags";
      test-a-misspelt-contract =
        refusal
          {
            facet = "misspelt";
            provider.misspelt.value = 5432;
          }
          "facet 'misspelt' carries a `refinedType`, but its contract is 'refine', so the type would never be read; declare `contract = \"refined\"`";
      test-a-type-that-is-not-refined =
        refusal
          {
            facet = "bare";
            provider.bare.value = 5432;
          }
          "facet 'bare' declares a `refinedType` that is not a refined type; build it with `genSchema.refined <base> <refinements>`";
      test-coerced-text-in-a-set = refusal {
        facet = "textPorts";
        provider.textPorts.value.ssh = "22";
      } (mergeRefuses "textPorts" "attrsOf" "a set");
      test-coerced-text-in-a-list = refusal {
        facet = "textPortList";
        provider.textPortList.value = [ "22" ];
      } (mergeRefuses "textPortList" "listOf" "a list");
      test-a-type-whose-merge-throws = refusal {
        facet = "picky";
        provider.picky.value = 22;
      } (mergeRefuses "picky" "picky" "22");
      test-the-direct-call-names-its-own-door = {
        expr = genLink.checkRefined "e" types.int 5432;
        expectedError = {
          type = "ThrownError";
          msg = exactly "gen-link.checkRefined: edge 'e' was given a type that is not a refined type; build it with `genSchema.refined <base> <refinements>`";
        };
      };
    };

  config.flake.testsError.guard-aspects = {
    test-two-claims-name-both-positions-at-normalize = {
      expr = (genLink.normalize claims).edges;
      expectedError = {
        type = "ThrownError";
        msg = exactly (guardAspects.clashRefusal "normalize" "b" "aa" "b");
      };
    };
    test-two-claims-name-both-positions-at-link = {
      expr = (genLink.link { } [ (guardAspects.asSource claims) ]).graph.edges;
      expectedError = {
        type = "ThrownError";
        msg = exactly (guardAspects.clashRefusal "link" "b" "aa" "b");
      };
    };
  };

  config.flake.testsError.guarded-partial-refusals =
    let
      facetOpt = genMerge.mkOption {
        type = genMerge.types.raw;
        default = null;
      };
      ks = {
        dbcap = {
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
      coreSrc = mkSrc [ "core" ] {
        fallback.dbcap.provides = [ "fallback" ];
      };
      guardOnly = genLink.link { } [
        coreSrc
        (mkSrc [ ] {
          app.includes = [ (guard { includes = [ (aspects.keyRef "nowhere/missing") ]; }) ];
        })
      ];
      guardWithSibling = genLink.link { } [
        coreSrc
        (mkSrc [ ] {
          app.includes = [
            (aspects.keyRef "core/fallback")
            (guard { includes = [ (aspects.keyRef "core/fallback") ]; })
          ];
        })
      ];
      guardAspectTarget = genLink.link { } [
        (mkSrc [ "core" ] {
          fallback.dbcap.provides = [ "fallback" ];
          web = guard { dbcap.provides = [ "web" ]; };
        })
        (mkSrc [ ] {
          app.includes = [
            (aspects.keyRef "core/fallback")
            (aspects.keyRef "core/web")
          ];
        })
      ];
      mixedCarrier = genLink.link { } [
        coreSrc
        {
          registry =
            (mkAspectRegistry {
              keySemantics = ks;
              modules = [
                { config.aspects.mx.includes = [ (aspects.keyRef "core/fallback") ]; }
                { config.aspects.mx = guard { includes = [ (aspects.keyRef "core/fallback") ]; }; }
              ];
            }).config.aspects;
          keySemantics = ks;
          origin = [ ];
        }
      ];
      unreadableBodies =
        let
          baseReg =
            (mkSrc [ ] {
              fnApp.includes = [ (aspects.keyRef "core/fallback") ];
              throwApp.includes = [ (aspects.keyRef "core/fallback") ];
            }).registry;
        in
        genLink.link { } [
          coreSrc
          {
            registry = baseReg // {
              fnApp = baseReg.fnApp // {
                includes = baseReg.fnApp.includes ++ [
                  {
                    __guard = true;
                    condition = throw "c";
                    body = x: x;
                  }
                ];
              };
              throwApp = baseReg.throwApp // {
                includes = baseReg.throwApp.includes ++ [
                  {
                    __guard = true;
                    condition = throw "c";
                    body = throw "body boom";
                  }
                ];
              };
            };
            keySemantics = ks;
            origin = [ ];
          }
        ];
      row0 = ''[{"from":"self/app","fromKind":"aspect","kind":"guard","position":0}]'';
      row1 = ''[{"from":"self/app","fromKind":"aspect","kind":"guard","position":1}]'';
      rowWeb = ''[{"from":"core/web","fromKind":"aspect","kind":"guardAspect","mixed":false}]'';
      rowMx = ''[{"from":"self/mx","fromKind":"aspect","kind":"guardAspect","mixed":true}]'';
      rowFn = ''[{"from":"self/fnApp","fromKind":"aspect","kind":"guard","position":1}]'';
      rowThrow = ''[{"from":"self/throwApp","fromKind":"aspect","kind":"guard","position":1}]'';
    in
    {
      test-guard-only-resolved-refuses-by-name = {
        expr = builtins.deepSeq guardOnly.resolved."self/app" true;
        expectedError = {
          type = "ThrownError";
          msg = exactly ''gen-link.link: `resolved."self/app"` is incomplete because aspect 'self/app' has undecided guard(s) in `includes`: ${row0}; read `partial.known.candidates."self/app"` and `partial.because` for the independently established candidates and undecided sources'';
        };
      };
      test-guard-with-sibling-resolved-refuses-by-name = {
        expr = builtins.deepSeq guardWithSibling.resolved."self/app" true;
        expectedError = {
          type = "ThrownError";
          msg = exactly ''gen-link.link: `resolved."self/app"` is incomplete because aspect 'self/app' has undecided guard(s) in `includes`: ${row1}; read `partial.known.candidates."self/app"` and `partial.because` for the independently established candidates and undecided sources'';
        };
      };
      test-partial-known-resolved-refuses-by-name-pointing-to-candidates = {
        expr = builtins.deepSeq guardWithSibling.partial.known.resolved."self/app" true;
        expectedError = {
          type = "ThrownError";
          msg = exactly ''gen-link.link: `partial.known.resolved."self/app"` is refused because aspect 'self/app' has undecided guard(s) in `includes` (${row1}) that could add or contest a provider; read `partial.known.candidates."self/app"` instead'';
        };
      };
      test-guard-aspect-target-refuses-by-name = {
        expr = builtins.deepSeq guardAspectTarget.resolved."self/app" true;
        expectedError = {
          type = "ThrownError";
          msg = exactly ''gen-link.link: `resolved."self/app"` is incomplete because aspect 'self/app' has undecided guard(s) in `includes`: ${rowWeb}; read `partial.known.candidates."self/app"` and `partial.because` for the independently established candidates and undecided sources'';
        };
      };
      test-guard-aspect-target-known-resolved-refuses-by-name = {
        expr = builtins.deepSeq guardAspectTarget.partial.known.resolved."self/app" true;
        expectedError = {
          type = "ThrownError";
          msg = exactly ''gen-link.link: `partial.known.resolved."self/app"` is refused because aspect 'self/app' has undecided guard(s) in `includes` (${rowWeb}) that could add or contest a provider; read `partial.known.candidates."self/app"` instead'';
        };
      };
      test-mixed-carrier-refuses-by-name = {
        expr = builtins.deepSeq mixedCarrier.resolved."self/mx" true;
        expectedError = {
          type = "ThrownError";
          msg = exactly ''gen-link.link: `resolved."self/mx"` is incomplete because aspect 'self/mx' has undecided guard(s) in `includes`: ${rowMx}; read `partial.known.candidates."self/mx"` and `partial.because` for the independently established candidates and undecided sources'';
        };
      };
      test-unreadable-function-body-refuses-by-name = {
        expr = builtins.deepSeq unreadableBodies.resolved."self/fnApp" true;
        expectedError = {
          type = "ThrownError";
          msg = exactly ''gen-link.link: `resolved."self/fnApp"` is incomplete because aspect 'self/fnApp' has undecided guard(s) in `includes`: ${rowFn}; read `partial.known.candidates."self/fnApp"` and `partial.because` for the independently established candidates and undecided sources'';
        };
      };
      test-unreadable-throwing-body-refuses-by-name = {
        expr = builtins.deepSeq unreadableBodies.resolved."self/throwApp" true;
        expectedError = {
          type = "ThrownError";
          msg = exactly ''gen-link.link: `resolved."self/throwApp"` is incomplete because aspect 'self/throwApp' has undecided guard(s) in `includes`: ${rowThrow}; read `partial.known.candidates."self/throwApp"` and `partial.because` for the independently established candidates and undecided sources'';
        };
      };
    };
}
