### This is the foundational config for all my projects. Each one uses this
### module and overrides what it wants.
###
### NB: This doesn’t enable any modules, simply configures them. The templates in
###     flaky-environments (and concrete projects) enable the modules, making it
###     easy to see which ones are applied to any given project.
###
### All available options for this file are listed in
### https://sellout.github.io/project-manager/options.xhtml
{
  config,
  lib,
  pkgs,
  ...
}: {
  project = {
    authors = [lib.maintainers.sellout];
    license = lib.mkDefault "AGPL-3.0-or-later";

    ## Packages to install in the devShells that reference projectConfiguration.
    devPackages = [
      ## language servers
      pkgs.bash-language-server
      pkgs.nil # Nix
    ];

    ## NB: This allows non-Nix users to contribute to the project.
    commit-by-default = lib.mkDefault true;

    stateVersion = 0;
  };

  imports = [
    ## tooling
    ./actionlint.nix
    ./ci.nix
    ./direnv.nix
    ./git.nix
    ./shellcheck.nix
    ./treefmt.nix
    ./vale.nix
    ## services
    ./flakehub.nix
    ./github.nix
    ./nix-ci.nix
    ./renovate.nix
    ## editors
    ./editorconfig.nix
    ./emacs
    ## other
    ./hacktoberfest.nix
  ];

  ## WAIT: In 2026, Hacktoberfest became a slopfest. Check back in 2027 to see
  ## if things have recovered.
  community.hacktoberfest.enable = false;

  programs.project-manager.enable = true;

  ## dependency management
  services.renovate.enable = true;

  ## development
  programs = {
    direnv.enable = true;
    # This should default by whether there is a .git file/dir (and whether it’s
    # a file (worktree) or dir determines other things – like where hooks
    # are installed.
    git.enable = true;
  };

  ## formatting
  editorconfig.enable = true;
  programs = {
    treefmt.enable = true;
    vale.enable = true;
  };

  ## CI
  services.garnix.enable = false; # This service is now dead, but may rise again
  services.nix-ci.enable =
    ## NOTE: There’s a subscription fee for using with private repos.
    !config.services.github.settings.repository.private;

  ## publishing
  services = {
    flakehub.enable = !config.services.github.settings.repository.private;
    flakestry.enable = !config.services.github.settings.repository.private;
    github.enable = true;
  };
}
