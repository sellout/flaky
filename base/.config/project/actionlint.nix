### Lints the GitHub Actions workflows that Project Manager generates.
{
  config,
  lib,
  pkgs,
  pmPkgs,
  ...
}: let
  ## actionlint’s knowledge of runners and actions lags GitHub’s, so this fills
  ## in what it doesn’t know yet.
  actionlintConfig = pkgs.writeText "actionlint.yaml" (builtins.toJSON {
    self-hosted-runner.labels =
      lib.unique (lib.collect lib.isString config.services.github.runners);
    paths.".github/workflows/**/*.yml".ignore = [
      ## WAIT: actionlint’s metadata for this action predates v3, which
      ##       deprecated `app-id` in favor of `client-id`.
      ''missing input "app-id" which is required by action "actions/create-github-app-token@v3"''
      ''input "client-id" is not defined in action "actions/create-github-app-token@v3"''
    ];
  });

  workflows =
    pkgs.linkFarm "github-workflows"
    (lib.mapAttrsToList (name: file: {
        name = ".github/workflows/${name}";
        path = file.source;
      })
      config.services.github.workflow);
in {
  config = lib.mkIf (config.services.github.workflow != {}) {
    project = {
      devPackages = [pkgs.actionlint];

      ## Older actionlints (at least 1.6.22 and 1.6.24, from Nixpkgs 22.11 and
      ## 23.05) crash on these workflows, so only check with ones that don’t.
      checks.actionlint = lib.mkIf (lib.versionAtLeast pkgs.actionlint.version "1.6.26") (
        pmPkgs.runStrictCommand "actionlint" {
          nativeBuildInputs = [pkgs.actionlint pkgs.shellcheck];
          SHELLCHECK_OPTS = "--exclude=${lib.concatStringsSep "," config.programs.shellcheck.directives.disable}";
        } ''
          cd ${workflows}
          actionlint -no-color -config-file ${actionlintConfig} .github/workflows/*
          mkdir -p "$out"
        ''
      );
    };
  };
}
