{
  config,
  lib,
  self,
  ...
}: {
  services.renovate.settings = let
    ## If all checks are expected to be run by CI, then we can allow automerge
    ## to happen after a successful CI run.
    automerge = let
      ## For each enabled CI service, the checks it can’t build.
      ## NOTE: Explicit `== true` because this value can be `null`.
      unbuildable =
        lib.optional (config.services.nix-ci.enable == true)
        config.services.nix-ci.unbuildableChecks
        ++ lib.optional config.services.garnix.enable
        config.services.garnix.unbuildableChecks;
      ## The checks that no enabled CI service builds (which is all of them if
      ## no CI service is enabled).
      unbuilt =
        lib.foldl' (acc: checks: builtins.intersectAttrs checks acc)
        config.project.checks
        unbuildable;
    in
      unbuilt == {};

    ## Sources that we either want to track closely or don’t change very often,
    ## and thus shouldn’t restricte the lock file updates.
    slowSources = [
      {owner = "nix-systems";}
      {
        owner = "numtide";
        repo = "flake-utils";
      }
      {owner = "sellout";}
    ];

    ## Whether an input matches one of our slow sources.
    isSlow = original:
      lib.any (source:
        lib.all (attr: lib.toLower (original.${attr} or "") == source.${attr})
        (lib.attrNames source))
      slowSources;

    ## The set of inputs that aren’t slow – Nixpkgs is the main one here, but
    ## plenty of other things like Homebrew casks, etc. fall into this bucket.
    fastInputs = let
      lockFile = "${self}/flake.lock";
      lock = lib.importJSON lockFile;
    in
      if builtins.pathExists lockFile
      then
        lib.attrNames (lib.filterAttrs (_: input:
          lib.isString input && !isSlow lock.nodes.${input}.original or {})
        lock.nodes.root.inputs or {})
      else [];
  in {
    labels = ["automated"];
    lockFileMaintenance = {
      inherit automerge;
      enabled = true;
      ## When there are no fast-changing inputs, we let Renovate update the lock
      ## file as frequently as possible, so we stay in sync with latest
      ## versions. When there are fast-changing inputs, we slow it down to
      ## weekly. Private repos are always weekly, because GitHub bills each PR’s
      ## CI run.
      schedule =
        if fastInputs == [] && !config.services.github.settings.repository.private
        then ["* * * * *"]
        else ["* 2-6 * * 0"];
      timezone = "America/Denver";
    };
    packageRules =
      if automerge
      then [
        {
          automerge = true;
          ## Don’t automerge updates of pre-release software.
          matchCurrentVersion = "!/^0/";
          ## Only automerge non-major version updates.
          matchUpdateTypes = ["minor" "patch"];
        }
      ]
      else [];
    platformAutomerge = true;
  };
}
