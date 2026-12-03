### Lints the GitHub Actions workflows that Project Manager generates.
{
  config,
  lib,
  pkgs,
  pmPkgs,
  ...
}: let
  ## actionlint’s knowledge of runners lags GitHub’s, so this fills in what it
  ## doesn’t know yet.
  actionlintConfig = pkgs.writeText "actionlint.yaml" (builtins.toJSON {
    self-hosted-runner.labels =
      lib.unique (lib.collect lib.isString config.services.github.runners);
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

      checks.actionlint =
        pmPkgs.runStrictCommand "actionlint" {
          nativeBuildInputs = [pkgs.actionlint pkgs.shellcheck];
          SHELLCHECK_OPTS = "--exclude=${lib.concatStringsSep "," config.programs.shellcheck.directives.disable}";
        } ''
          cd ${workflows}
          actionlint -no-color -config-file ${actionlintConfig} .github/workflows/*
          mkdir -p "$out"
        '';
    };
  };
}
