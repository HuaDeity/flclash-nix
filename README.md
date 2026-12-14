# FlClash for Nix

## Linux

Build [FlClash](https://github.com/concord-net/FlClash) from source on x86-64 or ARM64 Linux. The package includes Flutter, Concord, the Tailscale library, the Linux helper, and the Rust bridge.

| Branch | Upstream source | Run |
| --- | --- | --- |
| `main` | [`pre`](https://github.com/concord-net/FlClash/tree/pre) | `nix run github:HuaDeity/flclash-nix` |
| `release` | [`v0.9.6-pre.3+1`](https://github.com/concord-net/FlClash/releases/tag/v0.9.6-pre.3%2B1) | `nix run github:HuaDeity/flclash-nix/release` |

Install the desktop launcher with `nix profile install github:HuaDeity/flclash-nix`. The package is available as `packages.<system>.flclash` and the command is `flclash`. The old `flclash-rs` package and command remain available as aliases.

The lock file pins a reproducible snapshot. The [package](pkgs/flclash.nix) uses the version from the tag when one exists. Untagged builds use the upstream version, UTC commit date, and short revision. The build number for tagged builds uses the UTC commit hour so it stays reproducible.

Flutter 3.50.1 cannot compile this app in release mode. Until Nixpkgs provides 3.50.2 or later, we use its Flutter builder with the [3.50.3 SDK hashes from Nixpkgs PR #599480](https://github.com/NixOS/nixpkgs/pull/599480). The supported platforms are Linux x86-64 and ARM64.

TUN mode requires separate configuration of the privileged helper service on NixOS.

## Apple Silicon

Install and select full Xcode (CI uses 26.3 or 26.2). From a writable directory, run the test branch.

```sh
nix run github:HuaDeity/flclash-nix/test/macos-source#build-macos
```

The command creates `FlClash.app` in the current directory and refuses to overwrite an existing bundle. Move it to `~/Applications` to install it.

Nix supplies the pinned source, Flutter, Go, Rust and CMake. Flutter and Xcode run as your user because Swift Package Manager cannot start its sandbox inside the Nix builder. The build needs network access for dependencies and runs upstream build hooks. The resulting app is built locally outside the Nix store. Nix profiles and Cachix delivery of the app are Linux-only.

## Updating main

The [daily workflow](.github/workflows/update.yml) runs at 00:00 UTC or on demand. It refreshes the upstream source, Nixpkgs, Concord packaging, both submodule revisions, and the Dart lockfile. A pull request can merge automatically only after its exact revision passes both Linux builds. The release branch stays pinned.

To refresh locally, run `./update.sh` with Nix, Git, GitHub CLI, jq and Mike Farah’s yq v4 available. Review any changes to upstream build requirements such as the Go toolchain and vendor hash in [tsnet.nix](pkgs/tsnet.nix). Run `nix build .#flclash` to compile and test the package.
