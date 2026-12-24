# Normalize a source aspect registry into a source-relative, ORIGIN-FREE graph (design §statement 2):
# nodes keyed by their `.key`, `includes` extracted UNIFORMLY as id-edges. A registry is a labeled
# graph, not a tree of values (Neron 2015): nodes + `includes` edges. The two `includes` forms are
# authoring ergonomics only — by-value (target read from the value's `.key`) and by-key (keyRef, a
# dangling `@ref:` edge the union resolves) — and at the graph level the distinction DISAPPEARS. No
# content re-evaluation happens here. (`aspects` is NOT a dependency — parsing and the guard test ride `ref`.)
{
  prelude,
  ref,
}:
let
  refPrefix = "@ref:";
  hasRefPrefix = prelude.hasPrefix refPrefix;

  # An aspect NODE is a plain submodule value carrying the aspect signature. This distinguishes real
  # nodes from class content (deferredModule), facet VALUES (now declared options — decision 2 — never
  # nested aspects), and meta — none carry all four options. Wrapped-fn/guard aspects are bare records
  # lacking `id_hash`/`includes`, so they are DROPPED (out of base scope, decision 5). The `? key` /
  # `isAttrs` probe forces each candidate child to WHNF (the attrset head) ONLY — a class deferredModule
  # body is never forced, so "no content re-evaluation" holds in the deep sense (bounded head-touch).
  isNode = v: builtins.isAttrs v && v ? key && v ? name && v ? includes && v ? id_hash;

  # Enumerate every aspect node in the tree; a node's nested-aspect children ride its freeform attrs.
  # `includes` is removed before the child scan so by-value references (which name OTHER nodes already
  # enumerated from the tree) are not double-counted or cycled through.
  enumerate =
    node:
    [ node ]
    ++ prelude.concatMap enumerate (
      builtins.filter isNode (builtins.attrValues (builtins.removeAttrs node [ "includes" ]))
    );

  allNodes =
    registry: prelude.concatMap enumerate (builtins.filter isNode (builtins.attrValues registry));

  # The positions of the guards in one node's `includes`. A guard has no edge until its condition is
  # decided, and the edge relation holds only decided edges (ADR-0019). A guard never walked is not
  # "off", and a consumer can refuse it only if it is told, so `link` gives each one a manifest row.
  isGuard = inc: ref.isGuardLeaf inc && !(inc.__keyRef or false) && !(inc ? key);
  guardsAt =
    node:
    builtins.filter (i: isGuard (builtins.elemAt node.includes i)) (
      builtins.genList (i: i) (builtins.length node.includes)
    );

  # The position a refusal names. `edgesOf` reads the entries in order, so the one it refuses is the
  # first that is none of the four shapes; it is looked for only once there is a refusal to write.
  firstUnrecognised =
    node:
    let
      recognised =
        inc:
        builtins.isString inc
        || isGuard inc
        || builtins.isAttrs inc && ((inc.__keyRef or false) || inc ? key);
    in
    builtins.head (
      builtins.filter (i: !(recognised (builtins.elemAt node.includes i))) (
        builtins.genList (i: i) (builtins.length node.includes)
      )
    );

  # Extract one node's includes-edges. by-value: the target's `.key`. by-key (keyRef): an `@ref:` token
  # carrying the parsed ref. A guard adds no edge (`guardsAt` finds it); any other shape is
  # refused by name.
  edgesOf =
    door: resolveKey: node:
    prelude.concatMap (
      inc:
      if builtins.isAttrs inc && (inc.__keyRef or false) then
        let
          r = ref.parseRefAt door inc;
          token = refPrefix + ref.renderOrigin r.origin + "/" + r.key;
        in
        [
          {
            from = node.key;
            to = token;
            parsedRef = r;
          }
        ]
      else if builtins.isAttrs inc && inc ? key then
        [
          {
            from = node.key;
            to = inc.key;
            parsedRef = null;
          }
        ]
      else if builtins.isString inc then
        # A bare string is a by-key local reference (a bare string
        # is always a reference) — the same edge shape as by-value, its target the entry it names. It
        # is an IDENTIFIER, so it resolves through `prelude.identifierOf`'s identifier arm over this
        # registry's own nodes: one naming nothing is refused there, by name and catchably, naming
        # the door the caller invoked.
        [
          {
            from = node.key;
            to = resolveKey inc;
            parsedRef = null;
          }
        ]
      else if isGuard inc then
        [ ]
      else
        throw "${door}: aspect '${node.key}' has an includes entry ${
          if builtins.isAttrs inc then "that is a set with no `key`" else "of type ${builtins.typeOf inc}"
        } at position ${toString (firstUnrecognised node)}, expected an aspect value, a `keyRef`, a string naming an aspect of this source, or a guard${
          if builtins.isPath inc then
            "; a path is not read: define what it holds as a named aspect, and include that aspect by its name"
          else
            ""
        }"
    ) node.includes;

  # `door` is the published door the caller invoked — this library's `normalize`, or `link`, which
  # normalizes every source — so a refusal names it first (R6).
  normalizeAt =
    door: registry:
    let
      nodes = allNodes registry;
      nodesByKey = prelude.listToAttrs (
        map (n: {
          name = n.key;
          value = n;
        }) nodes
      );
      # Bound once per registry, so the resolver's index is built once and not per include. The
      # verdict is gen-aspects' own: the stamp and the key equal to the canonical entry's, the stamp
      # read guarded (a stamp-less value is "not this member", not an abort). Only the identifier
      # arm is reached from here; the verdict is what a declaration handed to the same binding meets.
      resolveKey =
        prelude.identifierOf
          {
            hint = "key";
            form = "an aspect node";
          }
          {
            entries = nodesByKey;
            isCanonical = v: k: (v.id_hash or null) == nodesByKey.${k}.id_hash && (v.key or null) == k;
          }
          door;
      allEdges = prelude.concatMap (edgesOf door resolveKey) nodes;
      refByToken = prelude.listToAttrs (
        map (e: {
          name = e.to;
          value = e.parsedRef;
        }) (builtins.filter (e: e.parsedRef != null) allEdges)
      );
      edges = map (e: { inherit (e) from to; }) allEdges;
    in
    {
      inherit nodesByKey edges refByToken;
    };
  normalize = normalizeAt "gen-link.normalize";
in
{
  inherit
    normalize
    normalizeAt
    isNode
    guardsAt
    hasRefPrefix
    refPrefix
    ;
}
