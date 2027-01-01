# Origin-rewrite (design §statement 2 / Federation step 1): a UNIFORM relabel over the normalized
# graph. `overlay` alone is shared-namespace (bare-id vertices collide); gen-link makes the union
# disjoint by first stamping every node with a federation origin — a relabelling, refused unless
# injective (Mokhov 2017). This is strictly MORE than gen-scope `gmap` on a value graph: the
# id-references are already normalized into graph edges, so ONE relabel touches every include, however
# it was authored. No content re-evaluation. Per-node `alias` renames a node's key here.
{
  prelude,
  scope,
  ref,
  normalize,
}:
let
  # Build the source-relative gen-scope graph: vertices = local keys, edges = local key -> key|@ref.
  toGraph =
    nodesByKey: edges:
    scope.graph.overlay (scope.graph.nodes (builtins.attrNames nodesByKey)) (scope.graph.edges edges);

  # The relabel: local key -> the node's federation IDENTIFIER (origin-qualified reference under the
  # assigned origin); @ref token -> the cross-origin target's identifier (read from the keyRef's OWN
  # origin, NEVER the assigned one — decision 6). gmap applies this to every vertex AND every edge
  # endpoint uniformly, so by-value and by-key edges are relabeled identically.
  relabelFn =
    {
      origin,
      nodesByKey,
      refByToken,
    }:
    k:
    if refByToken ? ${k} then
      ref.refIdentifier refByToken.${k}
    else if nodesByKey ? ${k} then
      ref.nodeIdentifier origin nodesByKey.${k}
    else
      throw "gen-link.rewrite: an includes entry in origin '${ref.renderOrigin origin}' names '${k}', which is not a key in this source's registry (check the includes entry naming it, or that a node with this key exists)";

  # Split an alias target ("apps/media/postgres") into { chain; last } so `identity.aspectKey` recomputes.
  splitSlash = ref.parsePath;

  # Apply an alias to a node: relabel its declared path, `meta.loc`, so `aspects.aspectKey` (= pathKey
  # meta.loc for a typed node, NOT `.key` and NOT `name`) recomputes to the new path. `name` and
  # `meta.aspect-chain` are its renderings and are rewritten to agree with it: a chain that contradicts
  # the declared path refuses by name. Overriding `.key` alone is DEAD — the identifier never reads it.
  # This makes the aliased node genuinely a different vertex (Fix 3). `alias` is passed EXPLICITLY (it
  # is `originStamp`'s formal, not this outer `let`'s).
  aliasNode =
    alias: k: n:
    if !(alias ? ${k}) then
      n
    else
      let
        segs = splitSlash alias.${k};
      in
      n
      // {
        key = alias.${k};
        name = prelude.last segs;
        meta = (n.meta or { }) // {
          aspect-chain = prelude.init segs;
          loc = segs;
        };
      };

  # The stamp itself. `link` calls it with the record it builds; the published door is below.
  # `door` is the published door the caller invoked, so a refused alias names it.
  stamp =
    {
      door ? "gen-link.originStamp",
      normalized,
      origin,
      alias ? { },
    }:
    let
      at = "${door}: in the source at origin '${ref.renderOrigin origin}', ";
      quoted = ks: builtins.concatStringsSep ", " (map (k: "'${k}'") ks);
      renames =
        if alias == null then
          { }
        else if builtins.isAttrs alias then
          alias
        else
          throw "${at}'alias' is ${builtins.typeOf alias}, expected a set of { <key> = <new path>; }, or null for no renames";
      aliasKey = k: renames.${k} or k;
      nodesByKey = prelude.listToAttrs (
        prelude.mapAttrsToList (k: n: {
          name = aliasKey k;
          value = aliasNode renames k n;
        }) normalized.nodesByKey
      );
      edges = map (e: {
        from = aliasKey e.from;
        to = if normalize.hasRefPrefix e.to then e.to else aliasKey e.to;
      }) normalized.edges;
      relabel = relabelFn {
        inherit origin nodesByKey;
        inherit (normalized) refByToken;
      };
      graph =
        if !(normalized ? linkEdges) then
          scope.graph.gmap relabel (toGraph nodesByKey edges)
        else
          let
            # Relabel the two positions separately so only a target read resolves that include.
            edgeShape = scope.graph.edge {
              from = "from";
              to = "to";
            };
            linkedEdge =
              e:
              let
                from = aliasKey e.from;
                to = if normalize.hasRefPrefix e.to then e.to else aliasKey e.to;
              in
              if builtins.isString from && builtins.isString to then
                scope.graph.gmap (
                  position:
                  if position == "from" then
                    relabel from
                  else
                    let
                      target = e.resolve or null;
                    in
                    if target == null then relabel to else ref.refIdentifier target
                ) edgeShape
              else
                scope.graph.edges [ { inherit from to; } ];
          in
          scope.graph.overlay (scope.graph.gmap relabel (scope.graph.nodes (builtins.attrNames nodesByKey))) (
            scope.graph.overlays (map linkedEdge normalized.linkEdges)
          );
      idToNode = prelude.listToAttrs (
        prelude.mapAttrsToList (_k: n: {
          name = ref.nodeIdentifier origin n;
          value = {
            inherit origin;
            node = n;
          };
        }) nodesByKey
      );
      # Counted before renaming: `nodesByKey` has already lost an aspect whose name was taken.
      given = builtins.attrNames normalized.nodesByKey;
      unknown = builtins.attrNames (builtins.removeAttrs renames given);
      # Compared on identifiers, not alias strings, which spell one path in several ways.
      collisions = prelude.filterAttrs (_: ks: builtins.length ks > 1) (
        builtins.groupBy (
          k: ref.nodeIdentifier origin (aliasNode renames k normalized.nodesByKey.${k})
        ) given
      );
      checked =
        # First and alone: a misspelt key changes which names are taken.
        if unknown != [ ] then
          throw "${at}'alias' names ${quoted unknown}, which this source does not define (it defines: ${quoted given})"
        else if builtins.length (builtins.attrNames idToNode) != builtins.length given then
          throw "${at}${
            builtins.concatStringsSep "; " (
              prelude.mapAttrsToList (id: ks: "aspects ${quoted ks} would all be named '${id}'") collisions
            )
          }. A name holds one aspect: alias to a free path, or alias the occupant away as well (a swap is allowed)."
        else
          null;
    in
    builtins.seq checked {
      inherit graph idToNode;
      referenceOf =
        key:
        ref.parseRefAt door {
          inherit origin;
          path = nodesByKey.${aliasKey key}.meta.loc;
        };
    };

  # `originStamp { alias ?; } origin normalized`. The one option,
  # `alias`, is a closed options set first, a `prelude.door` refused by name and catchably at
  # `originStamp opts`'s own WHNF. The origin is configuration and the normalized graph the subject the
  # stamp relabels, so `originStamp { } origin` is an injection mapped over subgraphs. The result is a
  # record, so the origin check is forced ahead of it: a bad origin is refused naming this door rather
  # than `renderOrigin`, at the call and not at a later field read.
  originStamp =
    prelude.door
      {
        name = "gen-link.originStamp";
        optional = [ "alias" ];
      }
      (
        o: origin: normalized:
        builtins.seq (ref.checkOrigin "originStamp" origin) (
          removeAttrs (stamp (o // { inherit normalized origin; })) [ "referenceOf" ]
        )
      );
in
{
  inherit
    stamp
    originStamp
    toGraph
    relabelFn
    ;
}
