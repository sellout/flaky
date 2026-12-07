{
  ELDEV_LOCAL,
  checkedDrv,
  emacs,
  emacsPackages,
  setUpEldev,
  stdenv,
  ...
}: src:
checkedDrv (stdenv.mkDerivation {
  inherit ELDEV_LOCAL src;

  name = "eldev doctor";

  nativeBuildInputs = [
    emacs
    # Emacs-lisp build tool, https://doublep.github.io/eldev/
    emacsPackages.eldev
  ];

  buildPhase = ''
    runHook preBuild
    ${setUpEldev (emacs.pkgs.withPackages (_: []))}
    eldev doctor
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    runHook postInstall
  '';
})
