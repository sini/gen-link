{ genLink, ... }:
{
  flake.tests.smoke.test-lib-evaluates = {
    expr = genLink ? link;
    expected = true;
  };
}
