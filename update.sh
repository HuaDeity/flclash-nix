#!/usr/bin/env bash
set -euo pipefail

# The release workflow sets the new tag in flake.nix before invoking this script.
target=${1:-pre}
current=$(jq -er '.nodes["flclash-src"].original.ref' flake.lock)
if [[ $current == pre ]]; then
  [[ $target == pre ]] || exit 1
else
  [[ $current == v* && $target == v* ]] || exit 1
fi

# Stage both files so a failed fetch leaves the checkout unchanged.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
nix flake update flclash-src nixpkgs concord --output-lock-file "$tmp/inputs.lock"
jq -e --arg ref "$target" '.nodes["flclash-src"].original.ref == $ref' "$tmp/inputs.lock" >/dev/null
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

# FlClash pins Concord independently of concord-nix. Verify the Go vendor
# tree for that exact source, including its local Tailscale replacement.
if modules=$(nix build --reference-lock-file "$tmp/flake.lock" --no-update-lock-file \
    --no-link --print-out-paths .#flclash.tsnet.goModules 2>"$tmp/tsnet.log"); then
  vendorHash=$(nix hash path "$modules")
else
  cat "$tmp/tsnet.log" >&2
  vendorHash=$(awk '
    /error: hash mismatch in fixed-output derivation .*concord-tsnet-[[:xdigit:]]+-go-modules[.]drv/ {
      if (getline && $1 == "specified:" && getline && $1 == "got:") print $2
    }
  ' "$tmp/tsnet.log")
fi
[[ $vendorHash =~ ^sha256-[A-Za-z0-9+/]{43}=$ ]] || exit 1

# Match tool/src/package/version.dart, including annotated tags.
if [[ $target == pre ]]; then
  tag=$(git ls-remote --tags https://github.com/concord-net/FlClash.git 'v*' |
    awk -v rev="$rev" '$1 == rev {sub(/^refs\/tags\//,"",$2); sub(/\^\{\}$/,"",$2); print $2}' |
    sort -Vr | sed -n '1p')
else
  tag=$target
fi
yq -o=json '.' "$src/pubspec.yaml" "$src/pubspec.lock" |
  jq -s --arg tag "$tag" --arg tsnetVendorHash "$vendorHash" '
    {tag: $tag, tsnetVendorHash: $tsnetVendorHash, version: .[0].version, dart: .[0].environment.sdk, lock: .[1]}
  ' > "$tmp/pubspec.json"
mv "$tmp/flake.lock" flake.lock
mv "$tmp/pubspec.json" pkgs/pubspec.json
