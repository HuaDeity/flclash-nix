{
  src,
  prismUiSrc,
  concordCore,
  callPackage,
  path,
  flutterPackages,
  stdenv,
  lib,
  flutter350,
  rustPlatform,
  runCommand,
  fetchurl,
  gtk3,
  libx11,
  libayatana-appindicator,
  sqlite,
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
  tsnet = callPackage ./tsnet.nix { inherit concordCore; };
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

  helper = callPackage ./helper.nix { inherit rustPlatform src version corePath; };
  rustApi = callPackage ./rust-api.nix { inherit rustPlatform src version; };

  # Dart 3.14.0 crashes compiling FlClash in release mode. Use the Linux
  # metadata from Nixpkgs PR 599480 until flutter350 includes the fix.
  flutter =
    if lib.versionAtLeast flutter350.version "3.50.2" then flutter350
    else flutterPackages.mkFlutter (
      (lib.importJSON (path + "/pkgs/development/compilers/flutter/versions/3_50/data.json"))
      // (lib.importJSON ./flutter-3.50.3.json)
      // { inherit (flutter350.unwrapped) patches; }
    );

  pubspecLock = lib.importJSON ./pubspec.lock.json;
in
flutter.buildFlutterApplication {
  inherit pname version;
  # The Dart package config reads path dependencies before unpacking the app.
  src = appSrc;

  # Nixpkgs infers the root language version from the lockfile. FlClash
  # uses Dart 3.10 syntax even though its dependencies require SDK 3.14.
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
  extraWrapProgramArgs = [ "--suffix" "LD_LIBRARY_PATH" ":" "${placeholder "out"}/app/${pname}/lib" ];

  postFixup = ''
    bundle="$out/app/${pname}"
    # The helper checks the exact bytes of the core. The original bundled
    # executable already has its Nix interpreter and runtime paths.
    install -m755 ${corePath} "$bundle/FlClashCore"
    install -m755 ${library} "$bundle/libconcord_tsnet.so"
    ln -s FlClash "$out/bin/flclash"
    ln -s FlClash "$out/bin/flclash-rs"
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    bundle="$out/app/${pname}"
    test -x "$bundle/FlClashHelperService"
    test -f "$bundle/lib/librust_api.so"
    cmp "${library}" "$bundle/libconcord_tsnet.so"
    cmp "${corePath}" "$bundle/FlClashCore"
    "$bundle/FlClashCore" run --help >/dev/null
    test -x "$out/bin/flclash"
    runHook postInstallCheck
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
