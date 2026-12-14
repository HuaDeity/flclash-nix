{
  rustPlatform,
  src,
  version,
  pkg-config,
  gtk3,
  libx11,
}:

rustPlatform.buildRustPackage {
  pname = "flclash-rust-api";
  inherit version src;
  sourceRoot = "source/plugins/rust_api/rust";
  cargoLock.lockFile = "${src}/plugins/rust_api/rust/Cargo.lock";
  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ gtk3 libx11 ];
}
