{
  pkgs,
  lib ? pkgs.lib,
}: let
  ## We need to tell Eldev where to find its Emacs package.
  ELDEV_LOCAL = lib.elisp.emacsPath pkgs.emacsPackages.eldev;

  ## Shell commands that set up Eldev to use the packages in `emacsWithPkgs`.
  setUpEldev = emacsWithPkgs: let
    elpa = "${emacsWithPkgs.deps}/share/emacs/site-lisp/elpa";
  in ''
    HOME="$(mktemp --directory --tmpdir fake-home.XXXXXX)"
    export HOME
    eldevPackages="$HOME/elpa"
    mkdir -p "$eldevPackages" "$HOME/.cache/eldev" "$HOME/.config/eldev"
    if [[ -d ${elpa} ]]; then
      ## Eldev requires the ELPA directory to be writable
      ln -s ${elpa}/* "$eldevPackages"/
    fi
    { ## In the config, because `--external` isn’t passed for `--packaged`.
      echo ';; -*- lexical-binding: t -*-'
      printf '(setf eldev-external-package-dir "%s")\n' "$eldevPackages"
    } >"$HOME/.config/eldev/config"
  '';
in {
  inherit ELDEV_LOCAL;

  checks = import ./checks {inherit ELDEV_LOCAL pkgs setUpEldev;};

  overlays.default = emacsOverlay: final: prev: {
    emacsPackagesFor = emacs:
      (prev.emacsPackagesFor emacs).overrideScope
      (emacsOverlay final prev);
  };

  package = pkgs.callPackage ./package.nix {inherit ELDEV_LOCAL setUpEldev;};
}
