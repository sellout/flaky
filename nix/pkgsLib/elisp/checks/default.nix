{
  ELDEV_LOCAL,
  pkgs,
  setUpEldev,
}: {
  doctor = pkgs.callPackage ./doctor.nix {inherit ELDEV_LOCAL setUpEldev;};
  lint = pkgs.callPackage ./lint.nix {inherit ELDEV_LOCAL setUpEldev;};
}
