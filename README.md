# FlClash for Nix

Build [FlClash](https://github.com/concord-net/FlClash) from source on x86-64 or ARM64 Linux. The package includes Flutter, Concord, the Tailscale library, the Linux helper, and the Rust bridge.

| Branch | Upstream source | Run |
| --- | --- | --- |
| `main` | [`pre`](https://github.com/concord-net/FlClash/tree/pre) | `nix run github:HuaDeity/flclash-nix` |
| `release` | [`v0.9.6-pre.3+1`](https://github.com/concord-net/FlClash/releases/tag/v0.9.6-pre.3%2B1) | `nix run github:HuaDeity/flclash-nix/release` |

Install the desktop launcher with `nix profile install github:HuaDeity/flclash-nix`. The package is available as `packages.<system>.flclash` and the command is `flclash`.

[concord-nix](https://github.com/HuaDeity/concord-nix) builds the core and Tailscale library at FlClash’s Concord revision and supplies the CA bundle. Both submodules use public GitHub inputs because upstream uses SSH URLs. Their `main` refs identify the branches. The exact commits in `flake.lock` come from FlClash’s Git tree. A checksum in `pkgs/pubspec.json` ties the three revisions together so an independent update cannot silently change the build. Use `./update.sh` on main and keep the release lock file pinned.

The lock file pins a reproducible snapshot. The [package](pkgs/flclash.nix) uses the version from the tag when one exists. Untagged builds use the upstream version, UTC commit date, and short revision. The build number for tagged builds uses the UTC commit hour so it stays reproducible.

Flutter 3.50.1 cannot compile this app in release mode. Until Nixpkgs provides 3.50.2 or later, we use its Flutter builder with the [3.50.3 SDK hashes from Nixpkgs PR #599480](https://github.com/NixOS/nixpkgs/pull/599480). The supported platforms are Linux x86-64 and ARM64.

TUN mode requires separate configuration of the privileged helper service on NixOS.

## Updating main

The [daily workflow](.github/workflows/update.yml) runs at 00:00 UTC or on demand. It refreshes the upstream source, Nixpkgs, Concord packaging, both submodule revisions, and the Dart lockfile. A pull request can merge automatically only after its exact revision passes both Linux builds. The release branch stays pinned.

To refresh locally, run `./update.sh` with Nix, Git, GitHub CLI, jq and Mike Farah’s yq v4 available. Review changes to [Concord’s Tailscale build](https://github.com/HuaDeity/concord-nix/blob/main/pkgs/tsnet.nix) when its Go dependencies change. Run `nix build .#flclash` to compile and test the package.
