# gen-link

[![CI](https://github.com/sini/gen-link/actions/workflows/ci.yml/badge.svg)](https://github.com/sini/gen-link/actions/workflows/ci.yml) [![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](https://opensource.org/licenses/MIT) [![Sponsor](https://img.shields.io/badge/Sponsor-%E2%9D%A4-pink?logo=github)](https://github.com/sponsors/sini)

Cross-flake aspect federation over origin-labeled subgraphs, implemented as a pure Nix library.

gen-link lets a downstream flake reuse aspects and registry components published by an *external* flake — rescoping them, aliasing individual nodes, and wiring cross-origin references recorded in a diffable bound-edge and guard manifest. A flake exports a subgraph of aspects; another flake imports it, links it against its own graph, and materializes the result.

gen-link is a **Class-B conductor**: it owns only *sequencing* plus three genuinely-new coordinates — an **origin coordinate**, a **disjoint-union-with-relabel** over origin-labeled subgraphs, and a **resolution manifest** — and **delegates every computation** to an existing gen sibling. It never hashes an identity (gen-schema does), never resolves an edge (gen-view's `referenceResolution` declares the query and gen-scope answers it), never checks a contract (gen-algebra / gen-schema do), never unions raw graphs (gen-scope does), never materializes (gen-view does). It stores nothing between calls and carries no domain knowledge (NixOS, home-manager, den).

## Table of Contents

- [Overview](#overview)
- [Position in the Ecosystem](#position-in-the-ecosystem)
- [Gen Ecosystem](#gen-ecosystem)
- [Usage](#usage)
- [The `link` Conductor](#the-link-conductor)
- [Declaring Facet Ports](#declaring-facet-ports)
- [Filling One Namespace from Several Contributors](#filling-one-namespace-from-several-contributors)
- [Public API](#public-api)
- [Testing](#testing)
- [Theoretical Foundations](#theoretical-foundations)

## Overview

A collection of aspects is a **labeled graph, not a tree of values** (Néron 2015): nodes (aspects), `includes` edges (references to nodes that already exist), a vocabulary (its `keySemantics`), and its declared holes (facet-requires — the open ports an importer fills). "Reuse a component" means "union a subgraph and resolve references across the seam," never "copy a value."

`link` federates a list of sources in six steps (§[The `link` Conductor](#the-link-conductor)). Two edge kinds, and only two — Backpack's import/signature duality (Kilpatrick 2014):

- **`includes` are concrete** — the target node exists (a guard is the exception, see step 6). A bare name names an aspect in the including registry. A typed by-value include first matches the including registry's declared path and identity stamp. Otherwise it follows a unique matching registration, with that source's aliases applied. Reading the target of an unclaimed or multiply claimed declaration gives a named refusal. Inline content without a registered node keeps the local edge behavior: link can read unrelated edges, and an attempt to resolve that inline target in the federation still reports a missing registry key. Use `keyRef "<origin>/<aspect>"` to select an explicit federation target. Two default-origin aspects declared at the same path carry the same stamp, so a local claim takes precedence.
- **holes are parametric** — a facet-require to a not-yet-present node, filled by `edges` at instantiation, and the only edge that folds into instantiation identity.

**Distinct origins make the union disjoint, and `link` checks that they are distinct.** Two flakes that each define `apps/media/pg` become distinct nodes because origin is a datum in the one content-address formula (§[Public API](#public-api) — Identity). **Instantiation creates identity** applicatively (Leroy 1995): `y/foo` wired to `self/pg` is a different node from `y/foo` wired to `y/pg`.

## Position in the Ecosystem

```
gen-prelude / gen-merge         (pure base — builtins + byte-mode module merge)
gen-algebra  — record algebra: has / assertSatisfies         (capability check)
gen-identity — hashIdentity                                  (the one mint)
gen-schema   — checkRefinements, refined                     (contracts)
gen-aspects  — keySemantics grammar, aspect identity          (aspect payload)
gen-scope    — algebraic-graph union/query (Mokhov 2017)      (graph primitives)
gen-graph    — reachability / condensation                    (visibility)
gen-view     — referenceResolution + viewRelation             (edge resolution, materialization)
gen-view     — viewRelation + placement                       (terminal move)

gen-link (Class B) — federation conductor
  depends on: gen-scope, gen-view, gen-schema, gen-algebra, gen-aspects (+ gen-prelude)
  owns:       origin coordinate · disjoint-union+relabel · resolution manifest
  stores:     nothing (accessor pattern)
  knows:      nothing about NixOS / den / aspect semantics
```

Consumers (den-hoag, and any downstream flake) wire gen-link the way den wires its substrate siblings: they supply the domain vocabulary; gen-link supplies the federation sequencing.

## Gen Ecosystem

| Library                                              | Role                                                                                                                                                                                                                                                                                                   |
| ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| [gen-prelude](https://github.com/sini/gen-prelude)   | Pure nixpkgs-lib-free utility base (builtins re-exports + vendored lib utils)                                                                                                                                                                                                                          |
| [gen-algebra](https://github.com/sini/gen-algebra)   | Pure primitives (record algebra, either, intensional identity)                                                                                                                                                                                                                                         |
| [gen-identity](https://github.com/sini/gen-identity) | The substrate's one identity mint — `hashIdentity`                                                                                                                                                                                                                                                     |
| [gen-schema](https://github.com/sini/gen-schema)     | Typed registries + `checkRefinements` / `refined`                                                                                                                                                                                                                                                      |
| [gen-aspects](https://github.com/sini/gen-aspects)   | Aspect type system (`keySemantics` grammar, the declared-path `key`, `keyRef`)                                                                                                                                                                                                                         |
| [gen-scope](https://github.com/sini/gen-scope)       | HOAG scope-graph evaluator + algebraic graphs (`overlay` / `gmap`)                                                                                                                                                                                                                                     |
| [gen-graph](https://github.com/sini/gen-graph)       | Accessor-based graph query combinators (reachability, condensation)                                                                                                                                                                                                                                    |
| [gen-view](https://github.com/sini/gen-view)         | The derived-view constructor (`referenceResolution` — the forward `includes` arm, delegating to gen-scope)                                                                                                                                                                                             |
| [gen-view](https://github.com/sini/gen-view)         | `viewRelation` + `placement` — the terminal move into a class evaluation. It replaced the retired gen-edge `(S,T,P,M)` algebra at this repository's one call site (the conductor oracle) before that retirement landed, and reaches here through `ci/flake.nix` alone — `lib/**` reads nothing from it |
| [gen-link](https://github.com/sini/gen-link)         | **This lib** — cross-flake aspect federation conductor                                                                                                                                                                                                                                                 |

## Usage

gen-link is **Class B**: nixpkgs-lib-free, depending only on gen-prelude and five sibling `.lib` values, each self-wiring its own deps. The `lib/**` surface is pure list/attr combinators + builtins — no module system, no `nixpkgs.lib` (enforced by `ci/tests/purity.nix`). The flake exposes a single `.lib` value output.

```nix
# flake.nix
{
  inputs.gen-link.url = "github:sini/gen-link";
  outputs = { gen-link, ... }:
    let link = gen-link.lib;
    in { /* ... */ };
}

# Or without flakes (siblings auto-derived from the pinned flake.lock):
let link = import ./gen-link { };
in { /* ... */ }
```

## The `link` Conductor

The single entry point is a pure `link` call. It stores nothing.

```nix
link {
  # edges: fill federation HOLES (facet-requires) only. Each filler is a node REFERENCE — a structured
  #   `{ origin; path }` or an origin-qualified path-string — bound by id, never a raw closure
  #   (defunctionalization, Reynolds 1972). `includes` are NEVER wired; the pipeline (not `edges`) fills
  #   context args (host/user/…). A key that is no DECLARED hole on that requirer is refused by name:
  #   the entries for a node are exactly its declared holes, no more (here) and no fewer (step 3).
  edges."b/apps/app".dbreq = "a/apps/media/pg";   # fill b/apps/app's `dbreq` facet-require with a's pg node
} [
  # sources: the origin-labeled subgraphs to federate. The importing flake joins as a source too, so
  #   `self/*` references resolve — `self` is the surface name for its origin []. Per-source `origin`
  #   (rescope) and `alias` (per-node rename) live on each entry; `keySemantics` is the source's facet
  #   vocabulary and is REQUIRED — a source with no facets writes `keySemantics = { }` and says so,
  #   because the omission's other reading ("the vocabulary was not passed") is what silently blinds
  #   the completeness guard to that source's own holes.
    { registry = self.aspects; origin = [ ]; keySemantics = ks; }               # importer; `self` origin = []
    { registry = a.aspects;    origin = [ "a" ]; keySemantics = ks; }           # no `origin`: the importer's own source
    { registry = b.aspects;    origin = [ "b" ]; keySemantics = ks;
      alias = { "apps/media/pg" = "apps/media/postgres"; }; }                    # per-node rename
]
→ {
  graph    = <origin-disjoint merged gen-scope subgraph>;   # not stored by gen-link; its edges are the certain includes only
  manifest = <ordered list of { kind; from; to; via }>;     # diffable: cross-origin edges bound, one { kind = "guard"; from; fromKind; position; } per guard in an aspect's includes, and one { kind = "guardAspect"; from; fromKind; mixed; } per guard aspect
  nodes    = { <id> = { origin; node }; };                  # the id → source-node index
  bound    = [ { identifier; relata; origin; node; identity } ];   # what `edges` bound, with the minted identity
  resolved = { <requirerId> = <resolved provider tags | null>; };   # per-requirer cross-origin resolution; refuses catchably by name when unsettled by an undecided guard, pointing to `partial`
  partial  = { known = { graph; candidates; resolved; }; because; }; # independently established candidates and settled resolutions beside the ordered guard manifest rows
}
```

**The six-step sequencing** (the only thing gen-link owns; every computation is delegated):

1. **Normalize + origin-rewrite each source.** Ingest the registry into a source-relative graph (nodes keyed by `.key`, one aspect to a name; `includes` — by-value or by-key — extracted uniformly into id-edges), then rename every node to its federation **identifier** under the assigned origin and swap every edge endpoint — a uniform relabel over gen-scope `gmap`, no content re-evaluation. Per-node `alias` renames apply here.
2. **Disjoint union.** `overlay` the origin-rewritten subgraphs (gen-scope). Given distinct origins, which `link` checks, the union is collision-free.
3. **Mint, in staged passes.** Each `edges` entry contributes a RELATUM to its requirer — label the facet name, value the filler's identifier — and every merged node is emitted to gen-scope's `mintStrata` at a pass derived from the edges graph. A relatum resolves only against what strictly earlier passes settled, so an ill-founded filling (a node filling its own hole, or a cycle) cannot resolve and is refused by name. An unwired required facet is a separate, loud, named error — forced on **every** field of the result, so the refusal is a property of the call rather than of a consumer that happened to read the manifest.
4. **Resolve cross-origin references.** Declare a gen-view `referenceResolution` (the forward `includes` arm, Néron et al. 2015 rule (X)) over the merged graph *as the scope*, injecting that same gen-scope as its query authority, with no boundary marks declared (`marks = _: [ ]`: the federation has no boundary vocabulary, and gen-view requires the field rather than defaulting it). Resolution is active-edge-driven and lazy — gen-link does not scan.
5. **Type-check each active cross-origin edge.** Capability → gen-algebra `record` (`requires ⊆ provides`); refined → the hole's tags as for capability, then the provider's `<facet>.value` through gen-schema `checkRefinements`. A type failure is a loud, named error at the edge.
6. **Record the manifest.** Every cross-origin `includes` edge that does not depend on a condition, and every wired hole, is written to a diffable bound-edge and guard manifest with both endpoints' identifiers and node kinds (a record of bound edges and guards, not a `flake.lock`-style content pin). gen-link gives an include behind a guard no edge: `graph.edges` holds the certain includes only, and `resolved` refuses catchably by name whenever an undecided guard (in `includes`, or at a guard aspect it reaches) could affect `includes` or any capability facet, pointing to `partial = { known; because; }`. Where a guard's body is plain data that writes neither `includes` nor any capability facet — or an aspect's own unconditional `provides` strictly shadows imports — no decision can change the answer and `resolved` serves it final without forcing any guard condition or body value. The manifest has one row for every guard written in an aspect's `includes`, `{ kind = "guard"; from; fromKind; position; }` (`position` counts from 0), with no `to`, `toKind` or `via`. The row says that a guard is there, not what it holds. These rows are partial evidence, and their form may change: they do not make the edges complete, and no query on the graph reads them. Read those rows before you order, count or lock the edges. gen-link does not open a guard, so the row is there whatever the guard holds, and one that names an aspect that does not exist, or a source that is not listed, links without an error. A hole declared inside a guard is not checked. An aspect that is itself a guard, or that has a guard among several definitions, is not a node. It has one row in the manifest, `{ kind = "guardAspect"; from; fromKind; mixed; }`, however often it is included, and nothing else in `link`'s result holds it. The row is partial evidence too: gen-link fires no condition and reads no body, so no hole inside the aspect is checked and no edge of it exists, nor of any aspect nested under it. `mixed = true` says that an unconditional definition stands beside the guards, and that content is not checked either. Nothing is refused for a guard aspect, and the other aspects are checked as ever. A guard assigned to a second aspect in a module (`config.aspects.copy = config.aspects.web`) is declared there too and has its own row, while `registry // { alias = registry.web; }` has one. A guard carries no namespace, so it is never told apart from an aspect of the same name: the plain one is served and the guard has its row. A guard put straight into the registry, not through the aspect type, has no declared path and no row. If another aspect includes it by its value, that aspect also gets a positional guard row, which does not name it.

Steps 1–2 are the "disjoint-union + relabel" owned row; step 6 is the "resolution manifest" owned row; steps 3–5 delegate. gen-link mints nothing itself: what it owns of step 3 is the pass derivation and the emitter list. gen-link holds no graph between calls — the merged `graph` is a gen-scope value returned to the caller.

### One name holds one aspect

A registry can be built from several sources' aspects, for example with `//`, and two different aspects can then carry one name, such as `b`. `normalize` and `link` refuse such a registry by name, with both registry positions, before either aspect is served. Give each its own name, or link them as separate sources, each with its own `origin`.

Two aspects are told apart by their identity, never by their content. An aspect built under a declared namespace (`providerPrefix`) has a different identity from a local one of the same name. Two sources that declare none mint one identity for one name, so nothing can tell them apart and one of them is served: build a source you mean to link with its own namespace (`providerPrefix`, an argument of `mkAspectModule` or `mkAspectOption`: `schema.mkAspectModule { providerPrefix = [ "them" ]; }`, or `options.aspects = schema.mkAspectOption { providerPrefix = [ "them" ]; };`), or name the aspect you mean with `keyRef "<origin>/<aspect>"`. Linking it as a source of its own does not help an include by value: where neither has a `providerPrefix`, the edge stays with the including source's aspect of that name. A second placement of one aspect (`registry // { alias = registry.role; }`) is not a second aspect: it adds no node, and its `includes` edges are listed once per placement.

### An aspect gen-aspects did not finish

A registry entry that is a set with `name` and `includes` and no `id_hash` was finished as an aspect by something other than gen-aspects, such as another aspect type's published namespace. It has no identity, so it can be no node. `link` and `normalize` refuse it by name and do not drop it; one refusal names the first such entry of a source. Only attribute names are read.

Build those aspects with gen-aspects, with `mkNamespace` or `mkAspectModule`, from the modules that define them, and link that registry. Handing the finished set to the constructor does not finish it: a namespace's `from` refuses it.

A registry carries no mark of which names are aspects, so a namespace field of that shape is refused too. Give `link` the registry without it: `removeAttrs registry [ "<field>" ]`.

Three mistakes look like lawful values and are not refused; `link` makes no node for them:

- raw definitions, such as `{ gear.nixos = { }; }`. Finish them with the constructor first.
- a registry handed one level too high, such as `{ aspects = registry; }`. Register the registry, not its parent.
- a nested set with `name` and `includes` put into a finished aspect, for example with `//`. Only the registry's own entries are tested, because a channel, a facet, a schema option or `meta` may lawfully hold that shape. Write a nested aspect in a module, so that gen-aspects finishes it.

## Declaring Facet Ports

A **facet is the sole typed port of federation** — the only place a federated edge acquires a type. Classes (payload) are moved to materialization unresolved; channels are inert data. A facet key is declared in a source's `keySemantics` with `category = "facet"` and a `contract` flavor (`"capability"` — default — or `"refined"`).

**A facet keySemantics entry MUST carry a real `.option`.** Without it, gen-aspects builds no facet option and the key falls through the freeform fallback into a *nested aspect* — which breaks the port model and pollutes the graph with spurious origin-stamped vertices. With the option declared, `node.<F>` is a genuine option value carrying the per-node contract.

```nix
# a facet option: a slot with the fields `value`, `provides` and `requires`, read per-node. Several modules can each set a field.
facetOpt = merge.mkOption { default = null; type = with merge.types; nullOr (either (lazyAttrsOf raw) raw); };

keySemantics = {
  nixos = { category = "class"; };                                    # payload — materialized, never typed
  dbcap = { category = "facet"; contract = "capability"; option = facetOpt; };
  dbreq = { category = "facet"; contract = "capability"; option = facetOpt; };
};
```

A node then expresses its role through that option's value:

```nix
config.aspects = {
  provider.dbcap = { provides = [ "read" "write" ]; };   # a capability PROVIDER
  requirer.dbreq = { requires = [ "read" ]; };           # a REQUIRER (an unfilled hole until wired)
};
```

**Capability** (default): `provides` / `requires` are role-tag lists. gen-link turns the provider's `provides` into a record and checks `requires ⊆ provides` via gen-algebra `record.has`, raising its **own named edge error** if a tag is missing (`record.assertSatisfies` is the secondary arbiter on success). Bracha & Cook (1990).

**Refined value** (`contract = "refined"`): the keySemantics entry carries a `refinedType`, a gen-schema refined type built with `genSchema.refined <base> <refinements>`. The provider writes the value it offers at the same facet key, as `<facet>.value`; the requirer writes `requires` there, which may be empty. `link` refuses a `refinedType` that `genSchema.refined` did not build, and one whose `contract` is missing or misspelt. Findler & Felleisen (2002); Rondon et al. (2008).

```nix
keySemantics.portFacet = { category = "facet"; contract = "refined"; option = facetOpt;
  refinedType = genSchema.refined genMerge.types.int [
    { check = v: v > 0; message = "the port must be positive"; }
  ]; };

config.aspects.pg.portFacet   = { value = 5432; };     # the provider
config.aspects.wiki.portFacet = { requires = [ ]; };   # the requirer; edges."app/wiki".portFacet = "db/pg"
```

- **What is checked.** First the tags in the hole's `requires`, if it lists any, as under capability. Then the base type, on the whole value. Then the conditions, on the value an ordinary option of that type would hold: `mkForce`, `mkDefault` and `mkIf` removed, defaults filled, text coerced. Here `-1` and `"5432"` are refused.
- **What is refused by name.** A provider that sets nothing at the facet, a bare value (`portFacet = 5432`; the refusal says to write `portFacet.value = …`), and a set without `value`. A slot holds only `value`, `provides` and `requires`, so any other field is refused too: it is a misspelling, or a record written without `value` around it. For a record that has a field called `value`, write `portFacet.value = { name = "MTU"; value = 1500; }`. An aspect that only includes a provider offers no value of its own. A value switched off by `mkIf false` is refused by the slot's own type, as an option without a definition.
- **A value that waits for a context.** `portFacet.value = { host, ... }: …` cannot be judged when the sources are linked, so it is refused as undecided. Offer one plain value, or one provider per value.
- **When.** Every edge in `edges` is checked when any field of `link`'s result is read. The check reads the value as deeply as the type and the conditions do, and no class content.
- **What a condition may do.** It answers true or false, and anything else is a failure. All conditions run once the base type holds, so none can rely on an earlier one. A condition that throws is refused with its own message. One that aborts, for example by reading an attribute that is missing, stops the evaluation.
- **A type that changes or refuses a value while merging it**, as `coercedTo` does, is judged by that merge, also inside a set or a list. When the merge itself refuses, the refusal names the type, and an ordinary option of the type shows the merge's own text.
- **Known gap.** Two kinds of wrong value still link when no condition reads them, where an ordinary option refuses them: a value refused only by the `merge` of a type that states neither `check` nor `verify`, and a wrong element of a nixpkgs list type that is refined and sits inside a set.
- **Do not put a secret in a facet value.** A refusal shows what it found.

**The slot type merges.** With `facetOpt` as above, one module can set `portFacet.value` and another `portFacet.provides`, and `mkForce` or `mkDefault` works on a single field. The `either … raw` arm merges nothing: it lets a bare value through to `link`, which refuses it and says what to write. A plain `merge.types.raw` slot also works, with one limit: only one module can write the slot.

A slot type of your own may declare only `value`, `provides` and `requires`. Another field with a default, such as `description`, is present on every provider, and `link` then refuses each of them.

Facets **type** an already-established edge; they never **resolve** one (resolution is the scope-graph query). Conflating the two would put a global constraint solve on the eval path.

## Filling One Namespace from Several Contributors

An origin names one source, so `link` does not assemble a namespace from parts. Today, merge first: contributors export *modules*, not evaluated registries; the importer evaluates them as one registry, with one `keySemantics`, and links that once. Do this only for contributors who mean to fill one namespace together: if two unrelated contributors use the same aspect name, the module rules combine their definitions into one aspect and nothing reports it, except that single values which differ are refused. Unrelated contributors belong at their own origins. **A module that two contributors both import applies twice**, doubling its `includes` and class content, unless it is imported by path (`./shared.nix`, not `import ./shared.nix`) or carries a `key`. A key is a promise that the modules carrying it are the same. If they are not, for example because two flakes pin different versions of one module, one is used and the other is dropped without a message: the one imported at the shallowest level wins, and at equal depth the first listed. If you need both versions, link them as two sources at two origins.

```nix
# mkRegistry evaluates a list of modules against one keySemantics (`ks`)
base = { key = "shared/base"; config.aspects = {
  base = { nixos = { }; dbcap.provides = [ "read" ]; includes = [ "helper" ]; };
  helper.nixos = { };
}; };
web = { imports = [ base ]; config.aspects.web = { nixos = { }; includes = [ "base" ]; }; };   # contributor 1
app = { imports = [ base ]; config.aspects.app = {                                             # contributor 2
  nixos = { }; dbreq.requires = [ "read" ]; includes = [ "base" ];
}; };

link { edges."ns/app".dbreq = "ns/base"; } [
  { registry = (mkRegistry [ web app ]).config.aspects; keySemantics = ks; origin = [ "ns" ]; }
]
```

**Making a broken promise loud.** Under gen-merge, a keyed module can also state what it was built with: `__keyEq = { subject = { source = self.narHash; inputs.nixpkgs = inputs.nixpkgs.narHash; }; decide = a: b: a == b; };`. Two modules with one `key` and different statements, or only one statement, are then refused by name instead of one being dropped. Set `_file` in each contributor's module, not in the shared one, and the message names the contributors. Only what `subject` states is compared, so add every input and argument that shapes the module, as plain data. nixpkgs' module system does not support this, and refuses a module that carries it.

**One source reached through two flakes.** `link` sees two entries at one origin and refuses them, because it cannot tell this from two different sources. If you know they are one source, keep one entry.

## Public API

The flake's `.lib` exposes:

### `link { edges ? {} } sources → { graph; manifest; nodes; bound; resolved; partial }`

The federation conductor (above). The options come first, one closed set, and the sources, the subject, last, so an unknown option is refused by name when `link opts` is formed. `sources` entries are `{ registry; keySemantics; origin ? []; alias ? {}; }` — `keySemantics` carries no default, and a source that omits it is refused by name; `alias` maps an aspect's key in that source to its new path (`null` means no renames), and one that would give two aspects the same name, or that names a key the source does not define, is refused by name, as is, even with no `alias`, a registry that holds one aspect under two keys; two sources at one origin are refused by name, `[ ]` and an omitted `origin` being one origin, the importer's, and so is an origin spelt `[ "self" ]`; `edges` is `{ "<requirerRef>" = { <facet> = "<fillerRef>"; }; }`, whose keys for a node must be exactly that node's declared holes. A `fillerRef` is an IDENTIFIER only — an origin-qualified path-string or structured `{ origin; path }` — never a declaration (a provider's stamped aspect value); handing it one is refused by name as `gen-link.link`.

**Guarded `includes`, guard aspects, and `.partial`.** `resolved` includes every aspect with definite `includes`, a `guard` entry in `includes`, or a `guardAspect` declaration (including mixed carriers carrying plain and guarded definitions). Without deciding any guard condition or forcing any guarded body's values, gen-link inspects which top-level keys a guarded body writes: where a guarded body writes neither `includes` nor any capability facet key (and, for a nested include under a guard aspect, not that nested segment), it cannot change resolution, so an aspect whose guards are all of that kind — or whose unconditional local `provides` strictly shadows imports (`localShadowsImport = true`) — serves its final answer in `resolved.<id>`, and an unconditional plain definition of a mixed carrier counts as a provider whenever no guarded fragment writes a capability facet. Whenever an aspect is unsettled by a guard writing `includes` or a capability facet, or by an unreadable guard body (such as a function, throw, `keyRef`, or `mkIf`), `resolved.<id>` refuses catchably by name listing the unsettling `guard` / `guardAspect` row(s) and pointing to `partial = { known; because; }`. `partial.because` holds the ordered `guard` and `guardAspect` manifest rows (`[ ]` when none exist) without forcing any guard condition or body; `partial.known` holds `{ graph; candidates; resolved; }`, where `known.graph` is the certain unconditional include graph, `known.candidates.<id>` lists every independently established 1-hop provider candidate (`[ { node; value; } ]`) pre-uniqueness/pre-shadowing, and `known.resolved.<id>` serves settled entries while refusing unsettled entries by name pointing to `known.candidates.<id>`.

### Identifier and identity

The substrate keeps two things apart, and this library used to merge them.

An **identifier** is the name a node carries as a vertex: the origin-qualified reference,
`"<origin>/<key>"`, with `[]` rendered `"self"`. It keys the node map, it is what an edge endpoint
names, and it is what an `edges` entry writes. It is a string a reader can write by hand.

★ **The federated reference grammar is ruled kind-qualified** — `namespace.<kind-segment>.name`,
one grammar with the local `den.aspects.name`, so that a cross-kind name collision is inexpressible
by construction rather than policed by a uniqueness check. That grammar is **not built here**: this
migration ships the two-segment form above. It is recorded so the current form is not mistaken for
the settled law.

An **identity** is the derived content-address, minted once per node by gen-identity's `hashIdentity`
and reached ONLY through gen-scope's minting entry. It rides as a FIELD on the node —
`(link {…} sources).nodes."<identifier>".identity` — never as its name.

**gen-link publishes no function that computes either one.** There is nothing to construct for an
identifier, and a second route to an identity would be a second minting authority. The four
functions that used to live here — `nodeId`, `keyRefTargetId`, `instantiatedId`, `bindNode` — are
retired: all four minted whatever input they were handed with no membership test, so keeping them
would have left the ill-founded instantiation expressible on the surface while it was inexpressible
through `link`.

**The manifest carries identifiers and kinds, never identities.** Ruling 5 rules the content-address
internal addressing only — consistent within an evaluation, with nothing durable depending on it
across them — and the manifest is designed for a consumer to serialize to a `gen-link.lock`. The
rows are therefore the readable coordinates, which is also the more useful artefact: an identity is
a computed value a human cannot read back, while the coordinates are the function's own INPUTS, so
a tool can reproduce or query the output from the rows and the identity rebuilds from them.

Each endpoint carries its node's **kind** alongside its identifier, under `fromKind` / `toKind` —
names deliberately distinct from the row's own `kind`, which means the row's sort (`"includes"`,
`"hole"`, `"guard"` or `"guardAspect"`) and is a property of the relation rather than of either endpoint. One string per endpoint
is what keeps the rebuild total once a federation mixes kinds: an identity is `"<kind>:" + digest`,
so the kind is only the tag prefix, and once the identity stops being serialized no other field
carries it. Without it a consumer holding a row could not name the kind to mint with.

### References & Origin

| Function       | Signature                               | Semantics                                                                                                              |
| -------------- | --------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| `parseRef`     | `ref → { __keyRef; origin; path; key }` | Parse a structured or string reference; `self` maps to origin `[]`. Slash-splitting delegates to gen-aspects `keyRef`. |
| `originLabel`  | `origin → string`                       | The raw `"/"`-joined origin list; `[]` → `""`. `renderOrigin` is what builds identifiers.                              |
| `renderOrigin` | `origin → string`                       | Surface rendering for manifests/errors/keys: `[]` → `"self"`.                                                          |

### Federation Steps

| Function        | Signature                                                    | Semantics                                                                                                                                                                                                                                                                                                                                      |
| --------------- | ------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `normalize`     | `registry → { nodesByKey; edges; refByToken }`               | Registry → source-relative, origin-free includes-graph. No content re-evaluation (bounded WHNF head-touch only). A guard in `includes` adds no edge and is not reported here, and neither is a guard aspect; `link` gives each a manifest row. Two different aspects under one name, and an entry of no recognised shape, are refused by name. |
| `originStamp`   | `{ alias ? {} } → origin → normalized → { graph; idToNode }` | The origin-rewrite: uniform relabel over gen-scope `gmap` (by-value and by-key edges alike) + per-node `alias`, refused by name when it would give two aspects one name or names no aspect of the source.                                                                                                                                      |
| `disjointUnion` | `[ { graph; idToNode } ] → { graph; idToNode }`              | `overlay` the origin-stamped subgraphs (gen-scope union monoid). Refuses subgraphs that share an identifier. It compares names, not origins: two subgraphs at one origin with no common name still join. `link` refuses any shared origin.                                                                                                     |

### Facets & Contracts

| Function          | Signature                                          | Semantics                                                                                                                                                                                               |
| ----------------- | -------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `holesOf`         | `ks → node → [facet]`                              | The node's facet keys whose value carries `requires` (unfilled holes, under either contract).                                                                                                           |
| `providesOf`      | `ks → node → [tag]`                                | Union of `provides` tags across the node's facet keys.                                                                                                                                                  |
| `requiresOf`      | `node → facet → [tag]`                             | The `requires` demand of a hole, under either contract.                                                                                                                                                 |
| `contractOf`      | `ks → facet → "capability" \| "refined"`           | The facet's contract flavor (default `"capability"`).                                                                                                                                                   |
| `checkCapability` | `edgeName → requires → provides → record \| throw` | `requires ⊆ provides` via gen-algebra `record.has`; own named error on a missing tag, `record.assertSatisfies` on success.                                                                              |
| `checkRefined`    | `edgeName → refinedType → value → value \| throw`  | gen-schema `checkRefinements`: the base type first, then the conditions; own named error on a violation. A type that `genSchema.refined` did not build is refused, except `null`, which checks nothing. |

### Manifest

| Function | Signature                                                               | Semantics                                                                                                                                                                                                                                                                                                                                                                                                       |
| -------- | ----------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `entry`  | `{ via ? null } → { kind; from; fromKind; to; toKind } → manifestEntry` | Construct one two-endpoint manifest entry. `kind` is the ROW's sort (`∈ { "includes", "hole" }`; the sorts `"guard"` and `"guardAspect"` have no `to`, `toKind` or `via`, and only `link` writes them); `fromKind`/`toKind` are the endpoint NODES' kinds. `via` is the one option; the five fields are one required open record (`from`/`to` have no natural order), and `via` given on it is refused by name. |
| `order`  | `[ entry ] → [ entry ]`                                                 | Deterministic ordering for diff stability, over all four sorts. The guards of one aspect are ordered by position, as a number. `guardAspect` rows come after every other row, by `from`.                                                                                                                                                                                                                        |

## Testing

The sufficiency claim — **gen-link sequences the real siblings and adds only origin + union + manifest** — is proven by the conductor oracle (`ci/tests/conductor-oracle.nix`), one chain end-to-end:

1. Origin-union two toy collections that each define `apps/media/pg` → assert their federated nodes have **distinct** origin-qualified identifiers.
2. Wire a capability edge and type-check it via gen-algebra; the unsatisfiable variant throws named.
3. Resolve the cross-origin include via gen-view `referenceResolution` → the requirer sees the provider's tags (a stubbed construct returns null and the assertion catches it — the construct is genuinely load-bearing).
4. Rebuild the wired node's identity from its identifier and its relatum's identity through gen-schema directly, and assert the minting run produced the same digest.
5. Materialize the linked node's class content through gen-view — the content is authored into the scope graph's data component, and the channel's `viewRelation` folds it into the cell `placement` names.

If any sibling were stubbed, the chain breaks.

```bash
nix develop ./ci --command ci              # run all tests, guarded
nix develop ./ci --command ci conductor-oracle  # run one suite, guarded
nix flake check ./ci                       # build + run the full suite; unguarded
```

`ci` refuses when anything under a declared read root is unknown to git — any extension or name,
`_`-prefixed included — and the remedy is `git add` or a move. The bare `nix-unit --flake ./ci#tests`
and `nix flake check ./ci` are unguarded: they read a git-filtered copy of the tree, so an untracked
cell is silently absent and the run stays green.

**343 tests across 33 suites** (`nix-unit --flake ./ci#tests` ⇒ `343/343 successful`): `alias`, `authority`, `conductor-oracle`, `contract`, `demo`, `doors`, `entry`, `facets`, `gen-ci-examples`, `guard-aspects`, `identifier`, `link`, `lock-shape`, `minting`, `normalize`, `origins`, `purity`, `ref`, `refined-canary`, `refined-link-accepted`, `refined-link-direct`, `refined-link-entry`, `refined-link-forcing`, `refined-link-held-accepted`, `refined-link-held-refused`, `refined-link-known-wrong`, `refined-link-known-wrong-controls`, `refined-link-raw-arm`, `refined-link-refused`, `refined-link-two-modules`, `rewrite`, `smoke`, and `union`. `identity` was renamed `identifier`, and `wire` split into `authority`, `lock-shape` and `minting`. The `purity` suite asserts the `lib/**` surface never touches `nixpkgs.lib`, enforcing the Class B invariant. `gen-ci-examples` is gen-harness's examples guard (declared in `ci/tests/examples.nix`, `gen.ci.examples`): it holds that `examples/` directory names equal the declared names, and that every declared example forces under `deepSeq`.

## Theoretical Foundations

| Feature                                                                                                   | Paper                                                                                                                                            |
| --------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| Registry as scope graph; resolution as name resolution; D\<I\<P visibility                                | Néron, Tolmach, Visser & Wachsmuth (2015) "A Theory of Name Resolution"                                                                          |
| End-of-path resolution over scopes                                                                        | van Antwerpen, Poulsen, Rouvoet & Visser (2018) "Scopes as Types"                                                                                |
| Disjoint union of subgraphs; overlay as the union monoid                                                  | Mokhov (2017) "Algebraic Graphs with Class"                                                                                                      |
| Hermetic linking with explicit signatures (holes)                                                         | Kilpatrick, Dreyer, Peyton Jones & Marlow (2014) "Backpack: Retrofitting Haskell with Interfaces"; Yang (2016) "Backpack to Work"                |
| Instantiation creates identity; **applicative** default (Leroy), generative alternative rejected (Dreyer) | MacQueen (1984) "Modules for Standard ML"; Leroy (1995) "Applicative Functors…"; Dreyer (2005) "Understanding and Evolving the ML Module System" |
| First-class linkable units                                                                                | Flatt & Felleisen (1998) "Units: Cool Modules for HOT Languages"                                                                                 |
| Binding-time analysis (per-node closed/open)                                                              | Jones, Gomard & Sestoft (1993) "Partial Evaluation and Automatic Program Generation"                                                             |
| The inspectable wrapped-fn functor realizing open aspects                                                 | Palmer et al. (2024) "Intensional Functions"                                                                                                     |
| Forward reference / reverse inter-type resolution                                                         | Hedin (2000) "Reference Attributed Grammars"; Hedin & Magnusson (2003) "JastAdd"                                                                 |
| Content-addressed identity                                                                                | Merkle (1987) hash trees                                                                                                                         |
| Capability contract (provide/require)                                                                     | Bracha & Cook (1990) "Mixin-based Inheritance"                                                                                                   |
| Refined-value contract                                                                                    | Findler & Felleisen (2002) "Contracts for Higher-Order Functions"; Rondon, Kawaguchi & Jhala (2008) "Liquid Types"                               |
| Nominal inhabitance (class IS-A)                                                                          | Pierce (2002) "Types and Programming Languages" §19.3                                                                                            |
| Defunctionalize hole-fillings to data before hashing                                                      | Reynolds (1972) "Definitional Interpreters for Higher-Order Programming Languages"                                                               |
| Dataflow-conduit homonym disambiguation (`pipe.channel`, NOT keySemantics channel)                        | Kahn (1974) "The Semantics of a Simple Language for Parallel Programming"                                                                        |
