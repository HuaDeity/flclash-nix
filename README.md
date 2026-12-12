# FlClash for Nix

Build [FlClash](https://github.com/concord-net/FlClash) from source on x86-64 or ARM64 Linux. The package includes Flutter, Concord, the Tailscale library, the Linux helper, and the Rust bridge.

| Branch | Upstream source | Run |
| --- | --- | --- |
| `main` | [`pre`](https://github.com/concord-net/FlClash/tree/pre) | `nix run github:HuaDeity/flclash-rs-nix` |
| `release` | [`v0.9.6-pre.3+1`](https://github.com/concord-net/FlClash/releases/tag/v0.9.6-pre.3%2B1) | `nix run github:HuaDeity/flclash-rs-nix/release` |

Install the desktop launcher with `nix profile install github:HuaDeity/flclash-rs-nix`. The package is available as `packages.<system>.flclash` and the command is `flclash`. The old `flclash-rs` package and command remain available as aliases.

The lock file pins a reproducible snapshot. When refreshing `main`, match the Concord and Prism UI inputs to the Git submodules recorded by FlClash, regenerate `pubspec.lock.json` from its Dart lockfile, and check the version and Go dependencies in `package.nix`.

TUN mode requires separate configuration of the privileged helper service on NixOS.
