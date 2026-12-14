{
  lib,
  runCommand,
  fetchurl,
  rustPackages_1_100,
  cmake,
  src,
  prismUiSrc,
  concordSrc,
  version,
  caBundle,
  flutterBuildFlags,
}:

let
  # Upstream's hooks need a writable Flutter SDK and the exact Go toolchain.
  flutter = fetchurl {
    url = "https://storage.googleapis.com/flutter_infra_release/releases/stable/macos/flutter_macos_arm64_3.50.2-stable.zip";
    sha256 = "b68ccf5b6632f71ab0c8c7071e9e5017880933a311c164a51c7d03719f7d9578";
  };
  go = fetchurl {
    url = "https://go.dev/dl/go1.27.3.darwin-arm64.tar.gz";
    sha256 = "dd3908cf20959d798c1e06ebe5b72213f0505ce01373b40ce3110975a6cd99c2";
  };
in
runCommand "flclash-${version}" {
  # Like nixpkgs xcodeenv, let Xcode manage its own SwiftPM sandbox.
  __noChroot = true;
  nativeBuildInputs = [ cmake rustPackages_1_100.cargo rustPackages_1_100.rustc ];
  meta = {
    description = "FlClash desktop proxy client with the Concord core";
    homepage = "https://github.com/concord-net/FlClash";
    license = lib.licenses.gpl3Only;
    mainProgram = "flclash";
    platforms = [ "aarch64-darwin" ];
  };
} ''
  export HOME="$TMPDIR/home"
  # Xcode resolves the build user to /var/empty unless Core Foundation also gets a home.
  export CFFIXED_USER_HOME="$HOME"
  mkdir -p "$HOME"
  export PATH="$PWD/flutter/bin:$PWD/go/bin:$PATH:/usr/bin:/bin:/usr/sbin:/sbin"
  xcodebuild -version
  /usr/bin/ditto -x -k ${flutter} .
  tar -xzf ${go}

  cp -R --no-preserve=mode ${src} source
  cd source
  mkdir -p plugins/prism_ui concord
  cp -R --no-preserve=mode ${prismUiSrc}/. plugins/prism_ui/
  cp -R --no-preserve=mode ${concordSrc}/. concord/
  install -m644 ${caBundle} concord/assets/ca-certificates.crt

  # Use the same native build hooks and architecture as tool/package.dart.
  export FLUTTER_XCODE_ARCHS=arm64 FLUTTER_MACOS_ARM64_ONLY=false
  flutter pub get --enforce-lockfile
  flutter build macos --release --no-pub ${lib.escapeShellArgs flutterBuildFlags}

  app="$out/Applications/FlClash.app"
  mkdir -p "$out/Applications" "$out/bin"
  mv build/macos/Build/Products/Release/FlClash.app "$app"
  for exe in FlClash FlClashCore; do
    test "$(lipo -archs "$app/Contents/MacOS/$exe")" = arm64
  done
  codesign --verify --deep "$app"
  "$app/Contents/MacOS/FlClashCore" run --help >/dev/null
  ln -s "$app/Contents/MacOS/FlClash" "$out/bin/flclash"
''
