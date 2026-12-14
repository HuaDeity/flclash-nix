{
  lib,
  callPackage,
  fetchurl,
  stdenv,
  src,
  prismUiSrc,
  concordSrc,
  concordCore,
  rustPlatform,
}:

let
  upstream = lib.importJSON ./upstream.json;
  inherit (upstream) tag;
  date = src.lastModifiedDate;
  base = lib.head (lib.splitString "+" upstream.version);
  version =
    if tag == "" then "${base}-nightly.${builtins.substring 0 8 date}.${src.shortRev}"
    else lib.replaceStrings [ "+" ] [ "." ] (lib.removePrefix "v" tag);
  caBundle = fetchurl {
    url = "https://curl.se/ca/cacert-2026-09-25.pem";
    hash = "sha256-pBtdNWrql6Up/ifg9zFtL52UbXWSdHbPnPG5BjfQBQU=";
  };

  flutterBuildFlags = [
    "--dart-define=APP_ENV=pre"
  ] ++ lib.optionals (tag != "") [
    "--dart-define=RELEASE_TAG=${tag}"
    "--build-name=${lib.head (lib.splitString "-" version)}"
    # Use the commit's UTC hour for a reproducible build number.
    "--build-number=${builtins.substring 0 10 date}"
  ];

  common = { inherit src prismUiSrc version caBundle flutterBuildFlags; };
in
if stdenv.hostPlatform.isDarwin then
  callPackage ./darwin.nix ({ inherit src prismUiSrc caBundle flutterBuildFlags concordSrc; })
else
  callPackage ./linux.nix (common // { inherit upstream concordCore rustPlatform; })
