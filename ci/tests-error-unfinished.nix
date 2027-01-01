# The text of the unfinished-aspect refusal (see `tests-error.nix` for why a second output).
{
  lib,
  genLink,
  genMerge,
  aspects,
  mkAspectRegistry,
  ...
}:
let
  f = import ./tests/_fixtures/unfinished.nix {
    inherit
      genLink
      genMerge
      aspects
      mkAspectRegistry
      ;
  };
  inherit (f) source from unfinished;
  refuses = expr: door: at: key: {
    inherit expr;
    expectedError = {
      type = "ThrownError";
      msg = "^${lib.escapeRegex (f.refusal door at key)}$";
    };
  };
  link = sources: (genLink.link { } sources).graph.edges;
in
{
  config.flake.testsError.unfinished = {
    test-link-names-the-door-the-origin-and-the-key = refuses (link [
      (from "pub" { gear = unfinished; })
    ]) "gen-link.link" " of the source at origin 'pub'" "gear";
    test-the-importer-s-source-is-named-self = refuses (link [
      (source (f.finished // { gear = unfinished; }))
    ]) "gen-link.link" " of the source at origin 'self'" "gear";
    test-normalize-names-its-own-door =
      refuses (genLink.normalize { gear = unfinished; }).edges "gen-link.normalize" ""
        "gear";
    test-a-wholly-unfinished-source-is-refused-once-by-its-first-entry = refuses (link [
      (from "pub" {
        anvil = unfinished;
        gear = unfinished;
      })
    ]) "gen-link.link" " of the source at origin 'pub'" "anvil";
    test-a-framework-field-of-that-shape-is-refused-by-its-name = refuses (link [
      (source f.withField)
    ]) "gen-link.link" " of the source at origin 'self'" "defaults";
  };
}
