{
  genLink,
  genMerge,
  aspects,
  ...
}:
let
  fixture = import ./_fixtures/inline-origin.nix { inherit genLink genMerge aspects; };
  userEdges = [
    {
      from = "corpus/user";
      to = "corpus/[x]";
    }
    {
      from = "corpus/user";
      to = "far/other";
    }
    {
      from = "corpus/user";
      to = "corpus/[x]";
    }
  ];
  projection = name: {
    expr = fixture.unrelated.${name};
    expected = userEdges;
  };
in
{
  flake.tests.inline-origin = {
    test-inline-record = projection "record";
    test-module-function-result = projection "function";
    test-split-aspect = projection "split";
    test-two-inline-levels = projection "nested";
    test-guarded-inline-is-sealed = {
      expr = {
        edges = fixture.inlineEdges.guard;
        rows = builtins.filter (row: row.kind == "guard") fixture.guards;
      };
      expected = {
        edges = [ ];
        rows = [
          {
            kind = "guard";
            from = "corpus/body";
            fromKind = "aspect";
            position = 0;
          }
        ];
      };
    };
    test-unrelated-foreign-target-stays-unread = projection "unregistered";
    test-unrelated-throwing-stamp-stays-unread = projection "unreadStamp";
  };
}
