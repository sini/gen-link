# The `link` API — the single entry point (design §Federation mechanism). A pure function that stores
# nothing. It owns only the SEQUENCING plus origin / union / manifest; every computation is delegated:
#   1. normalize + origin-rewrite each source          (normalize + rewrite; rides gen-scope gmap)
#   2. disjoint union                                   (union; gen-scope overlay)
#   3. type-check each wired facet, then MINT the whole federation in staged passes (contract; scope)
#   4. resolve cross-origin references over merged graph AS scope (gen-scope mkRoots/eval +
#      gen-view referenceResolution, whose query authority is that same gen-scope)
#   5. record the manifest                              (manifest)
# The importing flake joins as a source too (origin [] surfaced as `self`), so `self/*` resolves.
#
# ── WHY EVERY NODE IS AN EMITTER, AND NOT ONLY THE WIRED ONES ──
# The minting entry resolves a relatum only against the FROZEN SET, which holds what strictly
# earlier passes settled; a caller may not seed it, on the ground that a forgeable frozen set is a
# rule authors must obey rather than a construction. So a filler must be an emitter — and since any
# federation node may be named as a filler, EVERY node is one. There is no smaller migration: a
# scheme minting only the wired nodes would need the rest already in the frozen set, and the only
# door into that set is emission.
#
# ★★ THE CONSEQUENCE IS THAT THE VERTEX NAME IS NO LONGER A CONTENT-ADDRESS. This library used to
# key its graph by `aspectId`'s digest and hand a SECOND digest to a wired node, so a node had two
# values of one type and no name for the difference — `resolved` keyed one way and the bound record
# the other, a trap this file used to ship. ADR-0016 ruling 5 separates IDENTIFIER (the vertex name,
# the edge endpoint, what an emitter writes) from IDENTITY (the derived content-address), and the
# separation is what the migration buys: the identifier is the federation reference, the identity is
# minted once per node by the ONE authority, and a diagnostic names a reference a reader can read.
{
  prelude,
  scope,
  view,
  ref,
  normalize,
  rewrite,
  union,
  facets,
  contract,
  manifest,
}:
let
  door = "gen-link.link";

  identifierOf = r: ref.refIdentifier (ref.parseRefAt door r);

  # An `edges` filler is an IDENTIFIER — an origin-qualified reference, as a string or as the structured
  # `{ origin; path; }` — and a declaration (a stamped aspect value) is refused by name (B2 (b)). The
  # stamp such a value carries is its source tree's, not the federation's, which `link` mints inside
  # the call, so there is nothing to compare it against. The refusal is this door's, not `keyRef`'s.
  fillerIdentifierOf =
    site: filler:
    if
      builtins.isString filler || (builtins.isAttrs filler && filler ? path && !(filler ? id_hash))
    then
      identifierOf filler
    else
      throw "${door}: ${site} is ${
        if builtins.isAttrs filler && filler ? id_hash then
          "a declaration"
        else
          "a ${builtins.typeOf filler}"
      }; an edges filler is an identifier: an origin-qualified reference string (\"<origin>/<path>\") or { origin; path; }";

  # The minting kind of every federation node. One kind, because the identity key set is the node's
  # own identifier plus its relatum labels and nothing here relates two different sorts of thing.
  aspectKind = "aspect";

  # `link { edges ?; } sources`. The one option, `edges`, is a closed
  # options set first, a `prelude.door` refused by name and catchably at `link opts`'s own WHNF; the
  # sources are the subject, positional and last, so `link { edges = …; }` is a federation awaiting its
  # sources. Each source is a data element of that list, not a door step, so it keeps its closed check
  # (`registry` required; `origin`, `alias`, `keySemantics` read below), forced ahead of the result
  # record so the refusal meets the caller at the call.
  checkSource =
    s:
    let
      c = prelude.checkOptions "${door} (a source)" [ "registry" "origin" "alias" "keySemantics" ] (
        prelude.checkRequired "${door} (a source)" [ "registry" ] s
      );
    in
    builtins.seq (ref.checkOrigin "link" (c.origin or [ ])) c;

  link = prelude.door {
    name = door;
    optional = [ "edges" ];
  } (o: sources': linkChecked (o.edges or { }) sources');

  linkChecked =
    edges: sources':
    let
      # A non-list `sources` aborted uncatchably inside `map` (ADR-0025 item 1); refused by name here
      # instead.
      sources =
        if !(builtins.isList sources') then
          throw "${door}: 'sources' is ${builtins.typeOf sources'}, expected a list"
        else
          map checkSource sources';
    in
    builtins.seq (prelude.foldl' (_: s: builtins.seq s null) null sources) (
      builtins.seq (checkOrigins sources) (linkOf sources edges)
    );

  # Compared as `renderOrigin` spells them: injective but for `[ ]` and `[ "self" ]`. Reads origins only,
  # so a registry that throws cannot replace the refusal.
  checkOrigins =
    sources:
    let
      positions = builtins.genList (i: i) (builtins.length sources);
      originAt = i: (builtins.elemAt sources i).origin or [ ];
      which =
        is:
        "${if builtins.length is == 1 then "source" else "sources"} ${
          builtins.concatStringsSep ", " (map (i: toString (i + 1)) is)
        }";
      selfSpelt = builtins.filter (i: originAt i == [ ref.selfName ]) positions;
      byOrigin = builtins.groupBy (i: ref.renderOrigin (originAt i)) positions;
      shared = prelude.filterAttrs (_: is: builtins.length is > 1) byOrigin;
    in
    if selfSpelt != [ ] then
      throw "${door}: origin [ \"self\" ] on ${which selfSpelt}. `self` is how a reference names the importer: write `origin = [ ]` for the importer's own source, or give an external source an origin of its own."
    else if builtins.length (builtins.attrNames byOrigin) != builtins.length sources then
      throw "${door}: ${
        builtins.concatStringsSep "; " (
          prelude.mapAttrsToList (
            label: is:
            "${which is} share origin '${label}'${
              if label == ref.selfName then " (the importer's: `[ ]`, or no `origin`)" else ""
            }"
          ) shared
        )
      }. gen-link cannot tell one source reached twice from two different ones. If it is one source, keep one entry; if they differ, give each its own `origin`, or merge the contributors' modules into one registry and link that."
    else
      null;

  resolveInclude =
    claimsByKey: local: node: include:
    if
      (include.id_hash or null) == (local.nodesByKey.${include.key}.id_hash or null)
      && (include.meta.loc or null) == (local.nodesByKey.${include.key}.meta.loc or null)
    then
      null
    else
      let
        key = include.key;
        path = include.meta.loc or null;
        stamp = include.id_hash or null;
        registered = builtins.filter (claim: claim.path == path) (claimsByKey.${key}.${stamp} or [ ]);
        from = ref.nodeIdentifier local.origin node;
        labels = builtins.sort builtins.lessThan (map (claim: ref.renderOrigin claim.origin) registered);
      in
      if !builtins.isString stamp || !builtins.isList path then
        null
      else if registered == [ ] && path != [ ] && builtins.elem "includes" (builtins.tail path) then
        # Gen-aspects reserves the includes position below the root for inline content.
        null
      else if registered == [ ] then
        throw "${door}: aspect '${from}' includes '${key}' by value, but no registered source claims its declared identity. Register its source or use `keyRef \"<origin>/<aspect>\"` to select a registered target."
      else if builtins.length registered == 1 then
        (builtins.head registered).reference
      else
        throw "${door}: aspect '${from}' includes '${key}' by value, but sources '${builtins.concatStringsSep "', '" labels}' claim its declared identity. Use `keyRef \"<origin>/<aspect>\"` to select a registered target.";

  linkOf =
    sources: edges:
    let
      # ── steps 1+2: normalize + origin-rewrite + disjoint union ──────────────────────────────────
      stampedSources = map (
        s:
        let
          source = {
            inherit (normalized) nodesByKey guards hasInlineGuards;
            inherit origin;
            inherit (rewritten) graph idToNode referenceOf;
          };
          # Only the pre-alias node claims participate in matching. Reading them never reads includes.
          normalized = normalize.normalizeAt door origin (resolveInclude claimsByKey source) s.registry;
          origin = s.origin or [ ];
          rewritten = rewrite.stamp {
            inherit door normalized origin;
            alias = s.alias or { };
          };
        in
        source
      ) sources;

      # zipAttrsWith leaves each key's stamp groups lazy. Local matches never demand this index.
      claimsByKey =
        builtins.zipAttrsWith
          (
            _: claims:
            builtins.groupBy (claim: claim.stamp) (
              builtins.filter (claim: builtins.isString claim.stamp) claims
            )
          )
          (
            map (
              source:
              builtins.mapAttrs (key: claim: {
                inherit (source) origin;
                stamp = claim.id_hash;
                path = claim.meta.loc or null;
                reference = source.referenceOf key;
              }) source.nodesByKey
            ) stampedSources
          );

      merged = union.disjointUnion stampedSources; # { graph; idToNode } — both keyed by IDENTIFIER

      # per-source keySemantics keyed by origin label (for facet reads at the edges type-check, and
      # handed to the minting entry as its kind stratum).
      #
      # ★ AN OMITTED `keySemantics` IS REFUSED, NOT DEFAULTED TO `{ }`. The two readings of the
      # absence — "this source declares no facets" and "this source's vocabulary was not passed" —
      # are indistinguishable to a default, and the second one silently disables the completeness
      # guard for that source's OWN nodes: `holesOf { }` answers `[ ]` on a node that declares a
      # hole, so the federation links with the hole open and says nothing. A source that genuinely
      # has no facets writes `keySemantics = { }` and the decision is one an author made.
      ksByOrigin = prelude.listToAttrs (
        map (
          s:
          let
            label = ref.renderOrigin (s.origin or [ ]);
          in
          {
            name = label;
            value =
              s.keySemantics
                or (throw "gen-link.link: source at origin '${label}' declares no `keySemantics`, so its own facets — and every hole they declare — would be invisible. Declare the source's facet vocabulary, or `keySemantics = { }` if it genuinely has none.");
          }
        ) sources
      );
      # No merged node can carry an origin no source stamped, so this refusal is unreachable from the
      # surface today; it is here because a silent `{ }` is the very fallback the entry above removes.
      ksOf =
        origin:
        ksByOrigin.${ref.renderOrigin origin}
        or (throw "gen-link.link: no source declares origin '${ref.renderOrigin origin}', so its facet vocabulary cannot be read");

      entryOf =
        identifier: what:
        merged.idToNode.${identifier}
          or (throw "gen-link.link: ${what} names '${identifier}', which is not in the federation (check origin/path, or add its source)");

      # ── step 3a: type-check each wired facet, and read off the relata it contributes ────────────
      edgeEntryOf =
        requirerRef: fillings:
        # A non-set `edges.<requirerRef>` aborted uncatchably inside `mapAttrs` (ADR-0025 item 1);
        # refused by name here instead.
        if !(builtins.isAttrs fillings) then
          throw "${door}: edges entry '${requirerRef}' is ${builtins.typeOf fillings}, expected a set of { <facet> = <filler>; }"
        else
          let
            identifier = identifierOf requirerRef;
            rEntry = entryOf identifier "edges target '${requirerRef}'";
            rKs = ksOf rEntry.origin;
            # A hole filling contributes a relatum whose LABEL is the facet name, unprefixed, and whose
            # VALUE is the filler's identifier. ADR-0024 as amended makes the string that keys the
            # identity the same string an incident edge carries, so choosing a label is choosing a
            # traversal token — and `hole:` names the mechanism rather than the relation.
            relata = prelude.mapAttrs (
              facet: filler: fillerIdentifierOf "edges filler at '${requirerRef}.${facet}'" filler
            ) fillings;
            # ★ A FILLING FILLS A DECLARED HOLE, AND THAT IS THE OTHER HALF OF THE COMPLETENESS GUARD.
            # The guard below demands holes ⊆ wired; this demands wired ⊆ holes, and together the edges
            # entry set for a node IS its declared hole set. Without it an `edges` entry naming a facet
            # the source never declared was accepted — `contractOf` answers "capability" for any key at
            # all and `requiresOf` answers `[ ]` for an undeclared one, so the contract check passed
            # vacuously — and it still became a relatum, forking the requirer's instantiation identity
            # on a name no source declares (Backpack: a filling is against a SIGNATURE).
            holes = facets.holesOf rKs rEntry.node;
            # discharge each filled facet contract.
            typed = prelude.mapAttrsToList (
              facet: filler:
              let
                # The filler's IDENTIFIER (already computed in `relata`, and validated as a string by
                # `fillerIdentifierOf`), never the raw filler value: a structured `{ origin; path; }`
                # filler interpolated raw aborted uncatchably ("cannot coerce a set to a string",
                # ADR-0025 item 1). Every other message in this file names a
                # filler by its identifier, not its raw shape.
                fEntry = entryOf relata.${facet} "edges filler '${relata.${facet}}'";
                edgeName = "${requirerRef}#${facet} <- ${relata.${facet}}";
              in
              if !(builtins.elem facet holes) then
                throw "gen-link.link: edges entry '${requirerRef}.${facet}' names no declared hole on '${identifier}' (declared: ${
                  if holes == [ ] then "none" else builtins.concatStringsSep ", " holes
                }). Declare the hole (`${facet} = { requires = [ … ]; }`, with a `category = \"facet\"` keySemantics entry) or drop the filling."
              # The type would never be read, and every value would pass.
              else if rKs.${facet} ? refinedType && facets.contractOf rKs facet != "refined" then
                throw "${door}: facet '${facet}' carries a `refinedType`, but its contract is '${facets.contractOf rKs facet}', so the type would never be read; declare `contract = \"refined\"`"
              else if facets.contractOf rKs facet == "refined" then
                let
                  requires = facets.requiresOf rEntry.node facet;
                  offer = "${requirerRef}#${facet} <- ${relata.${facet}}.${facet}.value";
                  refinedType =
                    rKs.${facet}.refinedType
                      or (throw "gen-link.link: facet '${facet}' declared refined but carries no `refinedType` (a genSchema.refined <base> <refinements> type)");
                  missing = facets.noValueReason (ksOf fEntry.origin) fEntry.node facet;
                in
                # The tags a refined hole asks for are owed as they are under `capability`; the value on top.
                if !(builtins.isList requires) then
                  throw "${door}: '${requirerRef}.${facet}.requires' is ${builtins.typeOf requires}, expected a list of tags"
                else if
                  requires != [ ]
                  &&
                    contract.capability door edgeName requires (facets.providesOf (ksOf fEntry.origin) fEntry.node)
                    == null
                then
                  null
                # A raw refinements list, or a type `genSchema.refined` did not build, carries no `__schema`, and
                # `checkRefinements` would pass every value against it.
                else if !(builtins.isAttrs refinedType && refinedType ? __schema) then
                  throw "${door}: facet '${facet}' declares a `refinedType` that is not a refined type; build it with `genSchema.refined <base> <refinements>`"
                else if missing != null then
                  throw "${door}: edge '${edgeName}' has no value to check — '${relata.${facet}}' offers none at `${facet}`: ${missing}"
                else
                  # The verdict and not the value: `deepSeq` below would force what the type did not read.
                  builtins.seq (contract.refined door offer refinedType fEntry.node.${facet}.value) null
              else
                contract.capability door edgeName (facets.requiresOf rEntry.node facet) (
                  facets.providesOf (ksOf fEntry.origin) fEntry.node
                )
            ) fillings;
          in
          # deepSeq forces every contract check to RUN (its throws fire) before the record is read.
          builtins.deepSeq typed {
            inherit identifier relata;
            inherit (rEntry) origin node;
            site = "edges entry '${requirerRef}'";
          };
      wired = prelude.mapAttrsToList edgeEntryOf edges;

      # ── step 3b: the pass, DERIVED from the edges graph before any emitter exists ────────────────
      # A node with no fillings takes pass 0; a node all of whose fillers are assigned takes one more
      # than the greatest of theirs. The assignment is a pure function of { sources, edges }, so it is
      # invariant under presentation order BY CONSTRUCTION rather than by an author's discipline —
      # which is more than a user-declared index could offer, since only the edges graph determines
      # the answer and restating a derivable fact is how the two copies drift.
      #
      # ★★ THE BOUND IS NOT DEFENSIVE PROGRAMMING. An edges cycle has no finite depth, so an unbounded
      # fixpoint over one would diverge — and Nix's call-depth abort is not contained by `tryEval`.
      # Today's behaviour for a cycle is a SILENT well-formed identity; replacing a silent wrong
      # answer with an uncatchable hang is not an improvement. A node still unassigned when the bound
      # is reached is emitted at pass 0, where its relatum cannot resolve and the engine refuses it
      # BY NAME. This library detects no cycle: ADR-0033's `inexpressible, never detected` is
      # honoured at the level that owns it.
      fillersOf = prelude.foldl' (
        acc: w: acc // { ${w.identifier} = (acc.${w.identifier} or [ ]) ++ (builtins.attrValues w.relata); }
      ) { } wired;
      identifiers = builtins.attrNames merged.idToNode;
      assignPass =
        assigned:
        prelude.foldl' (
          acc: id:
          let
            fillers = fillersOf.${id} or [ ];
          in
          if acc ? ${id} then
            acc
          else if !(builtins.all (f: acc ? ${f}) fillers) then
            acc
          else if fillers == [ ] then
            acc // { ${id} = 0; }
          else
            acc
            // {
              ${id} = 1 + prelude.foldl' (m: f: if acc.${f} > m then acc.${f} else m) 0 fillers;
            }
        ) assigned identifiers;
      passes = prelude.iterateBounded (a: builtins.deepSeq a a) assignPass { } identifiers;
      passOf = id: passes.${id} or 0;

      # ── step 3c: the mint ───────────────────────────────────────────────────────────────────────
      # One emitter per edges entry, plus one per merged node no edges entry names. Two edges entries
      # resolving to ONE identifier therefore arrive as two emitters of one node, which the engine's
      # own merge rule collapses when they agree and refuses BY NAME when they do not — naming both
      # edges keys. Nothing here checks for that collision; it is the engine's rule doing the work.
      wiredIdentifiers = builtins.listToAttrs (
        map (w: {
          name = w.identifier;
          value = true;
        }) wired
      );
      mkEmitter = e: {
        inherit (e) identifier relata site;
        kind = aspectKind;
        pass = passOf e.identifier;
        # The federation's node values stay this library's own. The entry deep-forces its result, so
        # carrying aspect content through it would force every option of every node — a cost that
        # buys nothing here, because nothing across the seam reads a node.
        content = { };
      };
      emitters =
        map mkEmitter wired
        ++ map (
          id:
          mkEmitter {
            identifier = id;
            relata = { };
            site = "source '${ref.renderOrigin merged.idToNode.${id}.origin}'";
          }
        ) (builtins.filter (id: !(wiredIdentifiers ? ${id})) identifiers);

      # `mintStrata kinds emitters`: the kind stratum, as an already-evaluated value. The entry
      # forces it to weak head normal form and never reads it; `ksByOrigin` is a value by the time
      # this runs, so the property the argument boundary exists for holds.
      minted = scope.mintStrata ksByOrigin emitters;

      # ── unfilled-hole completeness guard over the MERGED requirer set (decision 7) ────────────────
      # `edgeEntryOf` only reaches requirers that `edges` NAMES, so a merged requirer carrying a `requires`
      # facet with NO `edges` entry would land unbound and `link` would SUCCEED silently. Drive
      # `facets.holesOf` over EVERY merged node and demand each declared hole is covered by an `edges`
      # entry for that node's reference.
      wiredFacetsById = prelude.listToAttrs (
        map (w: {
          name = w.identifier;
          value = builtins.attrNames w.relata;
        }) wired
      );
      unwiredHoleGuard = prelude.mapAttrsToList (
        identifier: en:
        let
          holes = facets.holesOf (ksOf en.origin) en.node;
          wiredFacets = wiredFacetsById.${identifier} or [ ];
          unfilled = builtins.filter (h: !(builtins.elem h wiredFacets)) holes;
        in
        if unfilled == [ ] then
          null
        else
          throw "gen-link.link: aspect '${identifier}' has unwired required facet(s): ${builtins.concatStringsSep ", " unfilled}. Wire each via `edges.\"${identifier}\".<facet> = <provider-ref>`."
      ) merged.idToNode;

      # ── step 4: resolve cross-origin references over the merged graph AS the gen-scope scope ──────
      # importIndex: each identifier -> the identifiers it includes (from the merged graph edges).
      importIndex = prelude.foldl' (
        acc: e: acc // { ${e.from} = (acc.${e.from} or [ ]) ++ [ e.to ]; }
      ) { } merged.graph.edges;
      # ── gen-scope's ENTRY RECORD ──
      # `mkRoots` returns `{ nodes, nodeOrder }` — the node set together with its DECLARED
      # vertex order — and every evaluator entry takes that whole record rather than a bare node
      # map. The two are near-indistinguishable to a caller and catastrophically different to an
      # enumerating read: handed a bare map, `allNodes` and friends answer with the record's own
      # key names and only a lookup of a known id is loud. Making the record the input TYPE is what
      # makes that call unwritable, so this library passes the record through rather than unwrapping
      # it. (`buildNodes` is a tombstone that says the same thing.)
      scopeRoots = scope.mkRoots {
        importGraph = merged.graph;
        # each node's decls carry its capability PROVIDES so the forward query resolves a requirer
        # (which provides nothing => local null) THROUGH its include edge to the provider.
        decls = prelude.mapAttrs (_id: en: {
          inherit (en) origin;
          key = en.node.key;
          provided = facets.providesOf (ksOf en.origin) en.node;
        }) merged.idToNode;
      };
      scopeSelf =
        scope.eval
          {
            parseParent = _id: null;
          }
          {
            children = _self: _id: { };
            imports = _self: id: importIndex.${id} or [ ];
            # The evaluation's boundary floor, which the resolution authority reads in every
            # resolution (ADR-0026; gen-scope D1). The federation is gen-authored and declares no
            # boundary, so none is stated — the same reason `marks` below is `_: [ ]`.
            marks = _self: _id: [ ];
            # gen-view's reference resolution (Néron et al. 2015 rule (X), the forward arm over the
            # include relation): resolves a node's nearest cross-origin PROVIDER's capability tags.
            # The requirer provides nothing, so it is not a binding and resolution walks the include
            # edge to the provider. A stubbed construct (`compute = _: _: null`) makes `resolved`
            # null, which the link/oracle assertions catch — the construct is genuinely load-bearing.
            #
            # ★ THE QUERY AUTHORITY IS INJECTED HERE, and it is the SAME `scope` this evaluator is
            # built from. gen-view holds no evaluator of its own, so the construct declares the query
            # and this library supplies the authority that answers it.
            #
            # ★★ THE THREE DISCIPLINE FLAGS ARE WRITTEN DOWN, AND THAT IS THE POINT OF THE MIGRATION.
            # They are set at exactly the values the delegate's defaults were silently supplying, so
            # this is a re-spelling and not a semantics change — but a default is a decision nobody
            # made and nobody can see, and D < I < P and the import closure are now decided IN THE
            # DECLARATION rather than three libraries away.
            #
            # ★ `wellFormed` AND `project` ARE TWO FIELDS BECAUSE THE DEFINING QUERY HAS TWO
            # OPERATORS. The predecessor fused them into one `select` that used `null` for both "not
            # a binding here" and "the value", so a provider whose tags were legitimately null was
            # indistinguishable from one that provided nothing.
            #
            # ★ `marks` IS `_: [ ]` BECAUSE THE FEDERATION DECLARES NO BOUNDARY. gen-view requires the
            # field (ADR-0026: a boundary the query may omit fails open), so "no marks" is written
            # down here, at the one site where an origin boundary would belong. None exists: an
            # origin is the federation's unit, cross-origin includes are its purpose, and a node
            # record carries `{ origin; key; provided; }` and nothing boundary-shaped.
            resolvedProvides =
              (view.referenceResolution {
                engine = scope;
                name = "resolvedProvides";
                wellFormed = n: (n.decls.provided or [ ]) != [ ];
                project = n: n.decls.provided;
                marks = _: [ ];
                localShadowsImport = true;
                transitiveImports = false;
              }).compute;
          }
          scopeRoots;
      # One row per guard written in an aspect's `includes`, same-origin or not: gen-link does not open
      # the guard, so what it may include, and from which origin, is not known. When no source carries
      # an inline guard (`hasInlineGuards == false`), skip per-node scanning altogether.
      guardState =
        if !(builtins.any (s: s.hasInlineGuards) stampedSources) then
          null
        else
          let
            byFrom = prelude.mapAttrs (
              from: en:
              map (position: {
                kind = "guard";
                inherit from position;
                fromKind = aspectKind;
              }) (normalize.guardsAt en.node)
            ) merged.idToNode;
            guardedIds = builtins.filter (id: byFrom.${id} != [ ]) (builtins.attrNames merged.idToNode);
            isUnsettled =
              fromId:
              let
                guards = byFrom.${fromId} or [ ];
              in
              guards != [ ]
              &&
                (facets.providesOf (ksOf merged.idToNode.${fromId}.origin) merged.idToNode.${fromId}.node) == [ ];
          in
          {
            inherit byFrom isUnsettled;
            rows = builtins.concatLists (builtins.attrValues byFrom);
            resolvedIds = prelude.unique (builtins.attrNames importIndex ++ guardedIds);
          };

      # Per-requirer resolution result (keyed by the requirer's identifier) — surfaced in the return
      # so it is observable/assertable (decision 4). Includes every node with definite includes OR a
      # guard in `includes`: an aspect with undecided guards fails closed by name unless its own local
      # `provides` strictly shadows imports (`localShadowsImport = true`).
      resolved =
        if guardState == null then
          prelude.listToAttrs (
            map (fromId: {
              name = fromId;
              value = scopeSelf.get fromId "resolvedProvides";
            }) (builtins.attrNames importIndex)
          )
        else
          prelude.listToAttrs (
            map (fromId: {
              name = fromId;
              value =
                if guardState.isUnsettled fromId then
                  throw "${door}: `resolved.\"${fromId}\"` is incomplete because aspect '${fromId}' has undecided guard(s) in `includes`: ${
                    builtins.toJSON guardState.byFrom.${fromId}
                  }; read `partial.known.candidates.\"${fromId}\"` and `partial.because` for the independently established candidates and undecided sources"
                else
                  scopeSelf.get fromId "resolvedProvides";
            }) guardState.resolvedIds
          );

      # cross-origin edges: reachability is validated by `entryOf` (throws named if a target is absent).
      crossOriginEdges = builtins.filter (
        e: (entryOf e.from "edge source").origin != (entryOf e.to "include target").origin
      ) merged.graph.edges;

      # ── step 5: the manifest ──────────────────────────────────────────────────────────────────────
      # Every row carries IDENTIFIERS AND KINDS, and never an identity. ADR-0016 ruling 5 rules the
      # derived content-address INTERNAL ADDRESSING ONLY — consistent within an evaluation, with
      # nothing durable depending on it across them — and this record is designed for a consumer to
      # serialize to a `gen-link.lock`. A serialized lock carrying identities is durable
      # cross-evaluation dependence on internal addressing, which is precisely and only what the
      # ruling forbids. What the rows carry instead is the identity function's own INPUTS, from which
      # the identity rebuilds — and the endpoint kinds are what keep that rebuild total once a
      # federation mixes kinds, because the kind is the identity's tag prefix and no other field
      # carries it once the identity stops being serialized.
      #
      # Each endpoint's kind is read from the MINTING RUN's own node record — the same value that
      # keyed that node's identity — rather than re-derived from anything here. A second derivation
      # of one fact is how the two answers start disagreeing.
      kindOf = identifier: minted.nodes.${identifier}.kind;
      manifestRow =
        kind: via: e:
        manifest.entryCore {
          inherit kind via;
          inherit (e) from to;
          fromKind = kindOf e.from;
          toKind = kindOf e.to;
        };

      # The hole rows are a rendering of the minting run's OWN edge rows rather than a second
      # derivation from the same `edges`: one row per relatum, carrying the label that keyed the
      # identity.
      manifestEntries = manifest.order (
        (map (manifestRow "includes" null) crossOriginEdges)
        ++ (map (e: manifestRow "hole" e.label e) minted.edges)
        ++ (if guardState == null then [ ] else guardState.rows)
        ++ guardAspectRows
      );
      # One row per guard aspect and fragment carrier a source declares, by its declared path, so a
      # second placement of it adds none. It is not a node: nothing mints it, checks a hole in it or
      # fires it. `mixed` says that an unconditional fragment stands beside the guards, so content that
      # no context decides is unchecked too; it is read off each fragment's `kind`, never its body.
      # gen-aspects marks `__judged` a carrier whose plain definition holds an undeclared key, which
      # answers it without building the fragments: that would read the nested aspects under the key.
      guardAspectRows = builtins.concatMap (
        s:
        if s.guards == [ ] then
          [ ]
        else
          prelude.mapAttrsToList (key: placed: {
            kind = "guardAspect";
            from = "${ref.renderOrigin s.origin}/${key}";
            fromKind = aspectKind;
            mixed = builtins.any (
              g: g ? __judged || g ? fragments && builtins.any (fragment: fragment.kind != "record") g.fragments
            ) placed;
          }) (builtins.groupBy ref.aspectKey s.guards)
      ) stampedSources;
    in
    # ★★ THE COMPLETENESS GUARD IS A PROPERTY OF THE CALL, NOT OF A READING PATTERN. It used to be
    # forced under `.manifest` alone, which made it reachable only for the consumer that read a
    # manifest: `graph`, `nodes`, `bound` and `resolved` all evaluated clean with a hole left open,
    # so every other reading got a silent pass. Mapping the force over EVERY field is what makes the
    # reach total BY CONSTRUCTION rather than by an enumeration the next field falls out of.
    # (The MINT's own refusal keeps its narrower reach — `.manifest` and every `identity` field —
    # because forcing every node's content-address is what a caller reading only `graph` is asking
    # not to pay. The guard here is a walk over the merged nodes' facet values.)
    prelude.mapAttrs (_field: value: builtins.deepSeq unwiredHoleGuard value) {
      # The edges are the certain includes only: a guard's is not among them, and has a manifest row.
      graph = merged.graph;
      # Both guards RUN before the manifest is observed: the completeness guard first, because an
      # unwired hole is an authoring omission whose message names the repair, then the mint, whose
      # refusal names an ill-founded relation.
      manifest = builtins.seq minted manifestEntries;
      # Each node under its identifier, carrying the identity as a FIELD rather than as its name.
      nodes = prelude.mapAttrs (
        identifier: en: en // { inherit (minted.nodes.${identifier}) identity; }
      ) merged.idToNode;
      # What `edges` bound, with the identity the fillings folded into.
      bound = map (
        w:
        {
          inherit (w)
            identifier
            relata
            origin
            node
            ;
        }
        // {
          inherit (minted.nodes.${w.identifier}) identity;
        }
      ) wired;
      # Exact resolution per requirer: settled aspects serve their resolved value, and aspects with
      # undecided `includes` guards not locally shadowed refuse catchably by name pointing to `partial`.
      inherit resolved;
      # Explicit partial view: independently established facts (`known`) beside the ordered undecided
      # guard rows (`because`). Never forces any guard condition or body.
      partial = {
        because =
          if guardState == null && guardAspectRows == [ ] then
            [ ]
          else
            manifest.order ((if guardState == null then [ ] else guardState.rows) ++ guardAspectRows);
        known =
          let
            candidatesQuery = scope.resolve {
              wf = scope.wellFormed {
                alphabet = [ "imports" ];
                expression = "imports?";
              };
              dataFilter =
                n:
                let
                  p = n.decls.provided or [ ];
                in
                if p != [ ] then p else null;
              mode = "reachable";
            };
            ids = if guardState == null then builtins.attrNames importIndex else guardState.resolvedIds;
          in
          {
            graph = merged.graph;
            candidates = prelude.listToAttrs (
              map (fromId: {
                name = fromId;
                value = map (a: {
                  inherit (a) node value;
                }) (candidatesQuery scopeSelf fromId).answers;
              }) ids
            );
            resolved =
              if guardState == null then
                resolved
              else
                prelude.listToAttrs (
                  map (fromId: {
                    name = fromId;
                    value =
                      if guardState.isUnsettled fromId then
                        throw "${door}: `partial.known.resolved.\"${fromId}\"` is refused because aspect '${fromId}' has undecided guard(s) in `includes` (${
                          builtins.toJSON guardState.byFrom.${fromId}
                        }) that could add or contest a provider; read `partial.known.candidates.\"${fromId}\"` instead"
                      else
                        scopeSelf.get fromId "resolvedProvides";
                  }) guardState.resolvedIds
                );
          };
      };
    };
in
{
  inherit link;
}
