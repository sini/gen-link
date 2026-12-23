# Disjoint union (design §statement 2 / Federation step 2): overlay the origin-stamped subgraphs.
# `overlay` is the union monoid — commutative, associative, idempotent (Mokhov 2017 §monoid). Every node
# id is origin-qualified, so two flakes' `apps/media/pg` are distinct nodes; two subgraphs that share an
# id are refused, not folded by idempotence. gen-link holds no graph between calls; the merged graph is a
# gen-scope value returned to the caller (accessor discipline).
{ prelude, scope }:
let
  disjointUnion =
    stamped: # list of { graph; idToNode; }
    let
      idToNode = prelude.foldl' (acc: s: acc // s.idToNode) { } stamped;
      namesOf = s: builtins.attrNames s.idToNode;
      given = prelude.foldl' (n: s: n + builtins.length (namesOf s)) 0 stamped;
      shared = builtins.attrNames (
        prelude.filterAttrs (_: ids: builtins.length ids > 1) (
          builtins.groupBy (id: id) (builtins.concatMap namesOf stamped)
        )
      );
      # An identifier's first segment is its whole origin, escaped.
      byOrigin = builtins.groupBy (id: builtins.head (builtins.split "/" id)) shared;
      holders =
        ids:
        builtins.filter (i: builtins.any (id: (builtins.elemAt stamped i).idToNode ? ${id}) ids) (
          builtins.genList (i: i) (builtins.length stamped)
        );
      # Reads names only, never a node or a graph.
      checked =
        if builtins.length (builtins.attrNames idToNode) == given then
          null
        else
          throw "gen-link.disjointUnion: ${
            builtins.concatStringsSep "; " (
              prelude.mapAttrsToList (
                origin: ids:
                "subgraphs ${
                  builtins.concatStringsSep ", " (map (i: toString (i + 1)) (holders ids))
                } share origin '${origin}' and overlap on ${
                  builtins.concatStringsSep ", " (map (id: "'${id}'") ids)
                }"
              ) byOrigin
            )
          }. If one subgraph was passed twice, pass it once; if they differ, stamp each at its own origin.";
    in
    builtins.seq checked {
      inherit idToNode;
      graph = scope.graph.overlays (map (s: s.graph) stamped);
    };
in
{
  inherit disjointUnion;
}
