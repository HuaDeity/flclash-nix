#!/usr/bin/env bash
set -euo pipefail

# Update only main. The release branch preserves its upstream tag and inputs.
[[ $(jq -r '.nodes["flclash-src"].original.ref' flake.lock) == pre ]] || {
  echo "Only the pre branch tracks updates." >&2
  exit 1
}

nix flake update flclash-src nixpkgs concord
rev=$(jq -er '.nodes["flclash-src"].locked.rev' flake.lock)
tree=$(gh api "repos/concord-net/FlClash/git/trees/$rev?recursive=1")
pin() {
  local sha
  sha=$(jq -er --arg path "$1" '.tree[] | select(.path == $path and .type == "commit") | .sha' <<< "$tree")
  [[ $sha =~ ^[0-9a-f]{40}$ ]]
  sed -i -E "s|github:$2/[0-9a-f]{40}|github:$2/$sha|" flake.nix
}
pin concord concord-net/concord
pin plugins/prism_ui chen08209/prism_ui
nix flake lock
src=$(nix flake archive --json | jq -er '.inputs["flclash-src"].path')

# Match tool/src/package/version.dart, including annotated tags.
tag=$(git ls-remote --tags https://github.com/concord-net/FlClash.git 'v*' |
  awk -v rev="$rev" '$1 == rev {sub(/^refs\/tags\//,"",$2); sub(/\^\{\}$/,"",$2); print $2}' |
  sort -Vr | sed -n '1p')
yq -o=json '.' "$src/pubspec.lock" | jq . > pkgs/pubspec.lock.json
yq -o=json '.' "$src/pubspec.yaml" |
  jq --arg tag "$tag" '{tag: $tag, version: .version, dart: .environment.sdk}' > pkgs/upstream.json
