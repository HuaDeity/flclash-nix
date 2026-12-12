{
  src,
  prismUiSrc,
  concordCore,
  buildGoModule,
  go_1_27,
  stdenv,
  lib,
  flutter350,
  rustPlatform,
  runCommand,
  fetchurl,
  gtk3,
  glib,
  libx11,
  libayatana-appindicator,
  sqlite,
  pkg-config,
  autoPatchelfHook,
  makeDesktopItem,
  copyDesktopItems,
}:

let
  pname = "flclash";
  version = "0.9.6-pre.3.1";
  tag = "v0.9.6-pre.3+1";
  appSrc = runCommand "${pname}-source" { } ''
    mkdir -p "$out"
    cp -R --no-preserve=mode ${src}/. "$out/"
    mkdir -p "$out/plugins/prism_ui"
    cp -R ${prismUiSrc}/. "$out/plugins/prism_ui/"
  '';
  # Concord checks the exact Go toolchain in crates/tsnet/go/go.mod.
  go = go_1_27.overrideAttrs {
    version = "1.27.3";
    src = fetchurl {
      url = "https://go.dev/dl/go1.27.3.src.tar.gz";
      sha256 = "6e7749035cf360f06b2575d162ea79df9fda8ef671889e5c375f8e50777f26bb";
    };
  };
  tsnet = (buildGoModule.override { inherit go; }) {
    pname = "flclash-tsnet";
    inherit (concordCore) version src;
    modRoot = "crates/tsnet/go";
    vendorHash = "sha256-r0W7pq7sl6md4+2x07+gubofV0d4vA/hqcNqicaMF9g=";
    buildPhase = ''
      runHook preBuild
      bash build.sh linux ${go.GOARCH} "$TMPDIR/lib"
      runHook postBuild
    '';
    doCheck = false;
    installPhase = ''
      install -Dm755 "$TMPDIR/lib/libconcord_tsnet.so" "$out/lib/libconcord_tsnet.so"
    '';
  };
  library = "${tsnet}/lib/libconcord_tsnet.so";
  core = concordCore.overrideAttrs (old: {
    pname = "flclash-concord-core";
    preBuild = (old.preBuild or "") + ''
      export CONCORD_TSNET_SHA256="$(sha256sum ${library} | cut -d ' ' -f1)"
    '';
    env = old.env // {
      CONCORD_PRODUCT_NAME = "FlClash";
    };
  });
  corePath = "${core}/bin/concord";
  caBundle = fetchurl {
    url = "https://curl.se/ca/cacert-2026-09-25.pem";
    hash = "sha256-pBtdNWrql6Up/ifg9zFtL52UbXWSdHbPnPG5BjfQBQU=";
  };

  helper = rustPlatform.buildRustPackage {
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
    doCheck = false;
  };

  rustApi = rustPlatform.buildRustPackage {
    pname = "flclash-rust-api";
    inherit version src;
    sourceRoot = "source/plugins/rust_api/rust";
    cargoLock.lockFile = "${src}/plugins/rust_api/rust/Cargo.lock";
    nativeBuildInputs = [ pkg-config ];
    buildInputs = [ glib gtk3 libx11 ];
    installPhase = ''
      runHook preInstall
      library="$(find target -path '*/release/librust_api.so' -print -quit)"
      install -Dm755 "$library" "$out/lib/librust_api.so"
      runHook postInstall
    '';
    doCheck = false;
  };

  pubspecLock = lib.importJSON ./pubspec.lock.json;
in
flutter350.buildFlutterApplication {
  inherit pname version;
  # The Dart package config reads path dependencies before unpacking the app.
  src = appSrc;

  pubspecLock = pubspecLock // {
    sdks = pubspecLock.sdks // {
      dart = ">=3.10.0 <4.0.0";
    };
  };
  customSourceBuilders = {
    # The application uses the SQLite library from Nixpkgs.
    sqlite3 = { src, ... }: src;
    # These versions no longer contain the CMake files expected by Nixpkgs.
    sqlite3_flutter_libs = { src, ... }: src;
    sqlcipher_flutter_libs = { src, ... }: src;
  };

  nativeBuildInputs = [
    autoPatchelfHook
    copyDesktopItems
  ];
  buildInputs = [ gtk3 libx11 libayatana-appindicator ];
  runtimeDependencies = [ sqlite ];
  flutterBuildFlags = [
    "--dart-define=APP_ENV=pre"
    "--dart-define=RELEASE_TAG=${tag}"
    "--build-name=0.9.6"
    "--build-number=2026121116"
  ];

  postPatch = ''
    install -Dm644 ${caBundle} concord/assets/ca-certificates.crt

    # The native artifacts come from the Nix Rust builds above.
    substituteInPlace pubspec.yaml \
      --replace-fail "      build_assets: true" "      build_assets: false" \
      --replace-fail '  user_defines:' $'  user_defines:\n    sqlite3:\n      source: system'
  '';

  preBuild = ''
    dir=libclash/linux-${if stdenv.hostPlatform.isAarch64 then "arm64" else "x64"}
    mkdir -p "$dir/nix"
    echo nix > "$dir/current"
    install -m755 ${corePath} "$dir/nix/FlClashCore"
    install -m755 ${library} "$dir/nix/libconcord_tsnet.so"
    install -m755 ${helper}/bin/FlClashHelperService "$dir/nix/FlClashHelperService"
    printf '{"coreSha256":"%s","files":["FlClashCore","FlClashHelperService","libconcord_tsnet.so","manifest.json"]}\n' \
      "$(sha256sum ${corePath} | cut -d ' ' -f1)" > "$dir/nix/manifest.json"
  '';

  postInstall = ''
    bundle="$out/app/${pname}"
    install -Dm755 ${rustApi}/lib/librust_api.so "$bundle/lib/librust_api.so"
    rm -f "$out/bin/libconcord_tsnet.so" "$out/bin/FlClashCore" "$out/bin/FlClashHelperService" "$out/bin/manifest.json"
    install -Dm644 assets/images/icon.png "$out/share/pixmaps/flclash.png"
  '';

  # Flutter resolves the bridge by its bare library name.
  extraWrapProgramArgs = ''--suffix LD_LIBRARY_PATH : "$out/app/${pname}/lib"'';

  postPhases = [ "finalizeBundle" ];
  finalizeBundle = ''
    bundle="$out/app/${pname}"
    # The helper checks the exact bytes of the core. The original bundled
    # executable already has its Nix interpreter and runtime paths.
    install -m755 ${corePath} "$bundle/FlClashCore"
    install -m755 ${library} "$bundle/libconcord_tsnet.so"
    test -x "$bundle/FlClashHelperService"
    test -f "$bundle/lib/librust_api.so"
    printf '{"coreSha256":"%s","files":["FlClashCore","FlClashHelperService","libconcord_tsnet.so","manifest.json"]}\n' "$(sha256sum "$bundle/FlClashCore" | cut -d ' ' -f1)" \
      | cmp - "$bundle/manifest.json"
    "$bundle/FlClashCore" run --help >/dev/null
    test -x "$out/bin/FlClash"
    ln -s FlClash "$out/bin/flclash"
    ln -s FlClash "$out/bin/flclash-rs"
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "com.follow.clash";
      desktopName = "FlClash";
      exec = "flclash";
      icon = "flclash";
      categories = [ "Network" ];
      startupWMClass = "com.follow.clash";
    })
  ];

  passthru = { inherit core helper rustApi tsnet; };

  meta = {
    description = "FlClash desktop proxy client with the Concord core";
    homepage = "https://github.com/concord-net/FlClash";
    license = lib.licenses.gpl3Only;
    mainProgram = "flclash";
    platforms = [ "x86_64-linux" "aarch64-linux" ];
  };
}
