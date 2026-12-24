# Facet contract type-check (design §facet: facets TYPE edges, never resolve them). Per ACTIVE edge:
# capability -> gen-algebra `record.assertSatisfies` (Bracha & Cook 1990 provide/require; requires ⊆
# provides, after list -> record); refined value -> gen-schema `checkRefinements` (Findler 2002 / Rondon
# 2008). gen-link READS the tags and SEQUENCES the check; satisfaction is the sibling's. A failure is a
# LOUD, named error at the edge.
{
  prelude,
  algebra,
  schema,
  facets,
}:
let
  inherit (algebra) record;

  # capability: turn the provides LIST into a record (tags -> marker fields -> record.fromAttrs), then
  # call record.assertSatisfies (which returns the record or throws). gen-link pre-computes `missing`
  # only to name the edge in the error; on success assertSatisfies IS the arbiter (load-bearing).
  # `door` is the published door the caller invoked, which the refusal names first (R6): the export
  # below, or `gen-link.link` for the edges `link` checks.
  capability =
    door: edgeName: requires: provides:
    let
      providesRecord = record.fromAttrs (prelude.genAttrs provides (_: true));
      missing = builtins.filter (t: !(record.has t providesRecord)) requires;
    in
    if missing == [ ] then
      record.assertSatisfies requires providesRecord
    else
      throw "${door}: edge '${edgeName}' fails capability — provider missing required tag(s): ${builtins.concatStringsSep ", " missing} (provides: ${builtins.concatStringsSep ", " provides})";

  # A value as a refusal shows it: a scalar as written, a long string cut, anything else by its type alone.
  shown =
    v:
    if builtins.isString v then
      "the string ${
        builtins.toJSON (if builtins.stringLength v > 60 then builtins.substring 0 60 v + "…" else v)
      }"
    else if builtins.isInt v || builtins.isFloat v || builtins.isBool v || v == null then
      builtins.toJSON v
    else if builtins.isFunction v then
      "a function"
    else
      "a ${builtins.typeOf v}";

  # refined: delegate to checkRefinements, which judges the base type and then the conditions; a non-empty
  # list is a loud error. A type carrying no `__schema` has nothing to judge by, so it is refused; null alone
  # is the direct door's "no type", which `link` refuses before it asks.
  refined =
    door: edgeName: refinedType: value:
    let
      innermost = type: if type ? __schema then innermost type.__schema.baseType else type;
      written = facets.unwrapped value;
      violations =
        builtins.addErrorContext "${door}: while checking the refined contract of edge '${edgeName}'"
          (schema.checkRefinements edgeName refinedType value);
    in
    if refinedType != null && !(builtins.isAttrs refinedType && refinedType ? __schema) then
      throw "${door}: edge '${edgeName}' was given a type that is not a refined type; build it with `genSchema.refined <base> <refinements>`"
    else if violations == [ ] then
      value
    else if (builtins.head violations).unset or false then
      throw "${door}: edge '${edgeName}' has no value to check: ${(builtins.head violations).message}"
    # A function where the type wants none waits for a context (a host, a user), so there is no value to judge yet.
    else if builtins.isFunction written && !((innermost refinedType).check written) then
      throw "${door}: edge '${edgeName}' is undecided at the link — expected ${refinedType.name or "?"}, found a function, which waits for a context; write a plain value"
    else
      throw "${door}: edge '${edgeName}' fails refinement — expected ${refinedType.name or "?"}, found ${shown written}: ${
        builtins.concatStringsSep "; " (map (v: v.message) violations)
      }";

  # Both published doors are POSITIONAL: their arity is structural and no
  # record check remains. Each takes the edge name, then the contract, then the subject, which is the
  # order of the authority it sequences: `checkRefined edgeName refinedType value` is gen-schema's
  # `checkRefinements fieldPath type value`, and `checkCapability edgeName requires provides` is
  # gen-algebra's `record.assertSatisfies required r` behind the name. The subject is what the door
  # checks and returns (the filler's value; the provider's tags, as their record), so a check applied
  # to a name and a contract is a predicate over providers. The name and the contract are two
  # configuration operands WITH a natural order, the authority's own, so the keyed-record ruling does
  # not reach them.
  checkCapability = capability "gen-link.checkCapability";
  checkRefined = refined "gen-link.checkRefined";
in
{
  inherit
    capability
    refined
    checkCapability
    checkRefined
    ;
}
