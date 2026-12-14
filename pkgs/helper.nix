{
  rustPlatform,
  src,
  version,
  corePath,
}:

rustPlatform.buildRustPackage {
  pname = "flclash-helper";
  inherit version src;
  sourceRoot = "source/services/helper";
  cargoLock.lockFile = "${src}/services/helper/Cargo.lock";
  preBuild = ''
    export CORE_NAME=FlClashCore
    export CORE_LIBRARY=libconcord_tsnet.so
    export CORE_SHA256="$(sha256sum ${corePath} | cut -d ' ' -f1)"
  '';
  postInstall = ''
    mv "$out/bin/helper" "$out/bin/FlClashHelperService"
  '';
}
