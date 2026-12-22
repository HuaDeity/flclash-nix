{
  src,
  update,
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
  upstream = lib.importJSON ./pubspec.json;
  inherit (upstream) tag;
  date = src.lastModifiedDate;
  base = lib.head (lib.splitString "+" upstream.version);
  version =
    if tag == "" then "${base}-nightly.${builtins.substring 0 8 date}.${src.shortRev}"
    else lib.replaceStrings [ "+" ] [ "." ] (lib.removePrefix "v" tag);
  appSrc = runCommand "${pname}-source" { } ''
    mkdir -p "$out"
    cp -R --no-preserve=mode ${src}/. "$out/"
    mkdir -p "$out/plugins/prism_ui"
    cp -R ${prismUiSrc}/. "$out/plugins/prism_ui/"
  '';
  core = concordCore.override ({
    productName = "FlClash";
    withTsnet = true;
  } // lib.optionalAttrs (upstream ? tsnetVendorHash) {
    # Use the same library for the embedded checksum and the desktop bundle.
    tsnet = concordCore.tsnet.overrideAttrs { vendorHash = upstream.tsnetVendorHash; };
  });
  library = "${core.tsnet}/lib/libconcord_tsnet.so";
  corePath = "${core}/bin/concord";
  helper = callPackage ./helper.nix { inherit rustPlatform src version corePath; };
  # FlClash 0.9.7 renamed both the plugin directory and the Rust library.
  pluginName = if upstream.lock.packages ? native then "native" else "rust_api";
  bridgeLibrary = "lib${pluginName}.so";
  rustApi = callPackage ./rust-api.nix { inherit rustPlatform src version pluginName; };

  # Dart 3.14.0 crashes compiling FlClash in release mode. Use the Linux
  # metadata from Nixpkgs PR 599480 until flutter350 includes the fix.
  flutter =
    if lib.versionAtLeast flutter350.version "3.50.2" then flutter350
    else flutterPackages.mkFlutter (
      (lib.importJSON (path + "/pkgs/development/compilers/flutter/versions/3_50/data.json"))
      // (lib.importJSON ./flutter-3.50.3.json)
      // { inherit (flutter350.unwrapped) patches; }
    );

  pubspecLock = upstream.lock;
in
flutter.buildFlutterApplication {
  inherit pname version;
  # The Dart package config reads path dependencies before unpacking the app.
  src = appSrc;

  # Nixpkgs infers the root language version from the lockfile. FlClash
  # uses Dart 3.10 syntax even though its dependencies require SDK 3.14.
  pubspecLock = pubspecLock // {
    sdks = pubspecLock.sdks // {
      inherit (upstream) dart;
    };
  };
  # FlClash uses plain SQLite. Skip the Nixpkgs builder's unused SQLCipher
  # download (no hash for 3.9.3) and load SQLite from Nixpkgs.
  customSourceBuilders.sqlite3 = { src, ... }: src;

  nativeBuildInputs = [
    autoPatchelfHook
    copyDesktopItems
  ];
  buildInputs = [ gtk3 libx11 libayatana-appindicator ];
  runtimeDependencies = [ sqlite ];
  flutterBuildFlags = [
    "--dart-define=APP_ENV=pre"
  ] ++ lib.optionals (tag != "") [
    "--dart-define=RELEASE_TAG=${tag}"
    "--build-name=${lib.head (lib.splitString "-" version)}"
    # Use the commit's UTC hour for a reproducible build number.
    "--build-number=${builtins.substring 0 10 date}"
  ];

  postPatch = ''
    install -Dm644 ${core.caBundle} concord/assets/ca-certificates.crt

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

  doCheck = true;
  checkPhase = ''
    runHook preCheck
    flutter test --no-pub test/common/release_asset_test.dart test/core/desktop/core_manifest_test.dart
    runHook postCheck
  '';

  postInstall = ''
    bundle="$out/app/${pname}"
    install -Dm755 ${rustApi}/lib/${bridgeLibrary} "$bundle/lib/${bridgeLibrary}"
    rm -f "$out/bin/libconcord_tsnet.so" "$out/bin/FlClashCore" "$out/bin/FlClashHelperService" "$out/bin/manifest.json"
    install -Dm644 assets/images/icon.png "$out/share/pixmaps/flclash.png"
    ln -s "$bundle/FlClash" "$out/bin/flclash"
  '';

  # Only Flutter needs patching. The core and tsnet must retain their exact hashes.
  dontAutoPatchelf = true;
  postFixup = ''
    autoPatchelf "$out/app/${pname}/FlClash" "$out/app/${pname}/lib"
  '';

  # Flutter resolves the bridge by its bare library name.
  extraWrapProgramArgs = [ "--suffix" "LD_LIBRARY_PATH" ":" "${placeholder "out"}/app/${pname}/lib" ];

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    bundle="$out/app/${pname}"
    test -x "$bundle/FlClashHelperService"
    test -f "$bundle/lib/${bridgeLibrary}"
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

  passthru.updateScript = lib.getExe update;

  passthru.tsnet = core.tsnet;

  meta = {
    description = "FlClash desktop proxy client with the Concord core";
    homepage = "https://github.com/concord-net/FlClash";
    license = lib.licenses.gpl3Only;
    mainProgram = "flclash";
    platforms = [ "x86_64-linux" "aarch64-linux" ];
  };
}
