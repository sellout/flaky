### This module tries to get a consistent set of Haskell packages that work
### everywhere.
###
### Tests should be disabled as tightly as possible, but we should try to use
### the same version of a package across all systems & compilers.
final: prev: hfinal: hprev:
{
  ## dhall-docs 1.0.12 doesn’t build against mmark 0.1 (in Nixpkgs 26.11).
  ##
  ## TODO: Remove this once dhall-docs has a release that includes
  ##       dhall-lang/dhall-haskell#2822.
  dhall-docs = let
    patch = final.fetchpatch {
      name = "dhall-docs-mmark-0.1.patch";
      url = "https://github.com/dhall-lang/dhall-haskell/commit/8c0fc3e34a145220c379f0eaa84c206d52802dfe.patch";
      relative = "dhall-docs";
      ## Hackage’s revision 1 already relaxes the `mmark` bound.
      excludes = ["dhall-docs.cabal"];
      hash = "sha256-P02qtoYk7I9tMHXvJ7bIvTQXu712clfxcMqVu1h1PP8=";
    };
  in
    ## This overlay can be applied more than once, but the patch can’t.
    if
      hprev.dhall-docs.version
      == "1.0.12"
      && !(builtins.elem patch (hprev.dhall-docs.patches or []))
    then
      final.haskell.lib.overrideCabal
      (final.haskell.lib.appendPatch hprev.dhall-docs patch)
      ## The doctests can’t find `Dhall.Docs.Store`’s dependencies in the
      ## sandbox, so only run the other suite.
      {testTargets = ["tasty"];}
    else hprev.dhall-docs;

  ghc-compat-plugin = hfinal.callHackageDirect {
    pkg = "ghc-compat-plugin";
    ver = "0.1.0.1";
    sha256 = "T4f8SJNQyrZER6om6+ns5FiXXYUDJp3FJ6T13+xHRBg=";
  } {};
}
// (
  ## path 0.9.6 requires filepath 1.4.100 (GHC 9.6)
  if final.lib.versionOlder hprev.ghc.version "9.6"
  then {
    path = hfinal.callHackageDirect {
      pkg = "path";
      ver = "0.9.5";
      sha256 = "x2U7M8xi9T1YAGwHBTtfJh1lL93LCXwPQTHm+mMmaBU=";
    } {};
  }
  else {}
)
## TODO: Various packages fail their tests on i686-linux. Should probably fix
##       them at some point.
// (
  if final.stdenv.hostPlatform.system == "i686-linux"
  then
    {
      aeson = final.haskell.lib.dontCheck hprev.aeson;
      base64 = final.haskell.lib.dontCheck hprev.base64;
      enummapset = final.haskell.lib.dontCheck hprev.enummapset;
      ## Tests run out of memory (at least on garnix)
      generic-arbitrary = final.haskell.lib.dontCheck hprev.generic-arbitrary;
      hackage-security = final.haskell.lib.dontCheck hprev.hackage-security;
      persistent = final.haskell.lib.dontCheck hprev.persistent;
      relude = final.haskell.lib.dontCheck hprev.relude;
      slist = final.haskell.lib.dontCheck hprev.slist;
      ## Stack smashing
      sqlite-simple = final.haskell.lib.dontCheck hprev.sqlite-simple;
      stan = final.haskell.lib.dontCheck hprev.stan;
      unordered-containers =
        final.haskell.lib.dontCheck hprev.unordered-containers;
      validity = final.haskell.lib.dontCheck hprev.validity;
    }
    // (
      if
        final.lib.versionAtLeast hprev.ghc.version "9.6"
        && final.lib.versionOlder hprev.ghc.version "9.8"
      then {
        retrie = final.haskell.lib.dontCheck hprev.retrie;
      }
      else {}
    )
  else {}
)
