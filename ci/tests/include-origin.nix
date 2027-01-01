{
  genLink,
  genMerge,
  aspects,
  ...
}:
let
  fixture = import ./_fixtures/include-origin.nix { inherit genLink genMerge aspects; };
  target = fixture.target;
in
{
  flake.tests.include-origin = {
    test-local = {
      expr = target fixture.local;
      expected = "left/b";
    };
    test-equal-default = {
      expr = target fixture.equalDefault;
      expected = "left/b";
    };
    test-registered = {
      expr = target fixture.registered;
      expected = "base/b";
    };
    test-explicit = {
      expr = target fixture.explicit;
      expected = "base/b";
    };
    test-local-claim-before-duplicate = {
      expr = target fixture.localClaim;
      expected = "left/local";
    };
    test-foreign-alias = {
      expr = target fixture.alias;
      expected = "base/pkg/renamed";
    };
    test-structured-path = {
      expr = fixture.nested;
      expected = [
        "base/pkg%2Fb"
        "base/pkg/b"
      ];
    };
    test-unread-foreign-body = {
      expr = target fixture.unreadBody;
      expected = "base/b";
    };
    test-unread-includes = {
      expr = fixture.unread;
      expected = [
        "base/b"
        "left/b"
        "left/user"
      ];
    };
    test-standalone = {
      expr = fixture.standalone;
      expected = [
        {
          from = "user";
          to = "b";
        }
      ];
    };
  };
}
