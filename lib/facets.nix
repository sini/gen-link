# Facet reading (design §facet; decision 2). A facet is the SOLE typed port of federation. A facet key
# F is declared in a source's `keySemantics` with `category = "facet"` and a `contract` flavor
# ("capability" | "refined"). The concrete per-node contract is read from the aspect NODE's value at F:
# a PROVIDER sets `F = { provides = [tags]; }`; a REQUIRER (hole) sets `F = { requires = [tags]; }`
# (capability). A facet only TYPES an edge — it never resolves one (that is the scope-graph query).
#
# Under a "refined" contract a PROVIDER sets `F = { value = <v>; }` at the same facet key, and `<v>` is what
# the requirer's refined type judges.
{ prelude, ref }:
let
  facetKeys = ks: builtins.attrNames (prelude.filterAttrs (_: e: (e.category or null) == "facet") ks);

  contractOf = ks: f: (ks.${f}.contract or "capability");

  # A facet value carrying a `requires` list is an unfilled capability HOLE.
  isHoleValue = v: builtins.isAttrs v && (v ? requires);

  holesOf = ks: node: builtins.filter (f: (node ? ${f}) && isHoleValue node.${f}) (facetKeys ks);

  # The demand of a capability hole: its `requires` tag list.
  requiresOf = node: f: (node.${f}.requires or [ ]);

  # A node's total capability PROVIDES: the union over its facet keys of any `provides` list it sets.
  providesOf =
    ks: node:
    prelude.unique (
      prelude.concatMap (
        f:
        if (node ? ${f}) && builtins.isAttrs node.${f} && (node.${f} ? provides) then
          node.${f}.provides
        else
          [ ]
      ) (facetKeys ks)
    );

  # The value inside its property wrappers (`mkForce`, `mkDefault`, `mkIf`, `mkOrder`, a one-entry `mkMerge`), for
  # telling a value that waits for a context and for naming what was written. What it HOLDS is gen-schema's answer.
  unwrapped =
    v:
    let
      tag = if builtins.isAttrs v then v._type or null else null;
    in
    if tag == "override" || tag == "if" || tag == "order" then
      unwrapped v.content
    else if tag == "merge" && builtins.length v.contents == 1 then
      unwrapped (builtins.head v.contents)
    else
      v;

  # Why a provider offers no decided value at F, or null when it does. The slot is read to its head and
  # the value to its own, never deeper: how much more is read is the contract's type's to say.
  noValueReason =
    ks: node: f:
    let
      slot = node.${f} or null;
      unknown = builtins.attrNames (
        removeAttrs slot [
          "value"
          "provides"
          "requires"
        ]
      );
      undecided = "depends on a context, so it is undecided at the link; write a plain value";
    in
    if !(builtins.elem f (facetKeys ks)) then
      "its source declares no facet `${f}`"
    else if slot == null then
      "it sets nothing there"
    else if ref.isGuardLeaf slot || builtins.isFunction slot then
      "what it sets there ${undecided}"
    else if !(builtins.isAttrs slot) then
      "it sets a bare ${builtins.typeOf slot}; write `${f}.value = …`"
    # A package is a set, so it passes the test above; its field names would tell its author nothing.
    else if !(slot ? value) && (slot.type or null) == "derivation" then
      "it sets a bare package; write `${f}.value = …`"
    else if !(slot ? value) then
      "it sets no `value` (it sets: ${builtins.concatStringsSep ", " (builtins.attrNames slot)})"
    # A record written bare that has its own `value`, or a misspelt field beside a right one, would be read as the slot.
    else if unknown != [ ] then
      "it sets ${
        builtins.concatStringsSep ", " (map (k: "`${k}`") unknown)
      }, and a slot holds only `value`, `provides` and `requires`; if the whole set is the value, write `${f}.value = { … }`"
    else if ref.isGuardLeaf (unwrapped slot.value) then
      "its `value` ${undecided}"
    else
      null;
in
{
  inherit
    noValueReason
    unwrapped
    facetKeys
    contractOf
    isHoleValue
    holesOf
    requiresOf
    providesOf
    ;
}
