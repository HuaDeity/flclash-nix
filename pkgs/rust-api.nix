{
  rustPlatform,
  src,
  version,
  pluginName,
  pkg-config,
  gtk3,
  libx11,
}:

rustPlatform.buildRustPackage {
  pname = "flclash-rust-api";
  inherit version src;
  sourceRoot = "source/plugins/${pluginName}/rust";
  cargoLock.lockFile = "${src}/plugins/${pluginName}/rust/Cargo.lock";
  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ gtk3 libx11 ];
}
