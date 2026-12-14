#!/usr/bin/env bash
set -euo pipefail

# Update only main. The release branch preserves its upstream tag and inputs.
[[ $(jq -r '.nodes["flclash-src"].original.ref' flake.lock) == pre ]] || {
  echo "Only the pre branch tracks updates." >&2
  exit 1
}

# Stage both files so a failed fetch leaves the checkout unchanged.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
nix flake update flclash-src nixpkgs concord --output-lock-file "$tmp/inputs.lock"
rev=$(jq -er '.nodes["flclash-src"].locked.rev' "$tmp/inputs.lock")
tree=$(gh api "repos/concord-net/FlClash/git/trees/$rev?recursive=1")
# Keep the branch declarations and lock the exact gitlinks from FlClash.
pin() {
  local sha repo
  sha=$(jq -er --arg path "$2" '.tree[] | select(.path == $path and .type == "commit") | .sha' <<< "$tree")
  [[ $sha =~ ^[0-9a-f]{40}$ ]] || return 1
  repo=$(jq -er --arg name "$1" '.nodes[$name].original | .owner + "/" + .repo' flake.lock)
  nix flake prefetch --json "github:$repo/$sha" | jq -e '.locked + {narHash: .hash}'
}
concord=$(pin concord-src concord)
prism=$(pin prism-ui-src plugins/prism_ui)
jq -S --argjson concord "$concord" --argjson prism "$prism" '
  .nodes["concord-src"].locked = $concord | .nodes["prism-ui-src"].locked = $prism
' "$tmp/inputs.lock" > "$tmp/flake.lock"
src=$(nix flake archive --reference-lock-file "$tmp/flake.lock" --no-update-lock-file --json | jq -er '.inputs["flclash-src"].path')

# Match tool/src/package/version.dart, including annotated tags.
tag=$(git ls-remote --tags https://github.com/concord-net/FlClash.git 'v*' |
  awk -v rev="$rev" '$1 == rev {sub(/^refs\/tags\//,"",$2); sub(/\^\{\}$/,"",$2); print $2}' |
  sort -Vr | sed -n '1p')
yq -o=json '.' "$src/pubspec.yaml" "$src/pubspec.lock" |
  jq -s --arg tag "$tag" '
    {tag: $tag, version: .[0].version, dart: .[0].environment.sdk, lock: .[1]}
  ' > "$tmp/pubspec.json"
mv "$tmp/flake.lock" flake.lock
mv "$tmp/pubspec.json" pkgs/pubspec.json
