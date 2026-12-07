{
  ELDEV_LOCAL,
  checkedDrv,
  emacs,
  emacsPackages,
  setUpEldev,
  stdenv,
}: src: epkgs: let
  emacsWithPkgs = emacs.pkgs.withPackages (e:
    [
      e.elisp-lint
      e.package-lint
      e.relint
    ]
    ++ epkgs e);
in
  checkedDrv (stdenv.mkDerivation {
    inherit ELDEV_LOCAL src;

    name = "eldev lint";

    nativeBuildInputs = [
      emacs
      emacsPackages.eldev
    ];

    buildPhase = ''
      runHook preBuild
      ${setUpEldev emacsWithPkgs}
      eldev --debug lint --required
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p "$out"
      runHook postInstall
    '';
  })
