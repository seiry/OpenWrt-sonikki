#!/usr/bin/env bash
# Points the packages at the latest Concord release. Prints the new version, or nothing when the
# packages already have it. Needs GH_TOKEN and gh.
set -euo pipefail
cd "$(dirname "$0")/.."

release=$(gh api repos/concord-net/concord/releases/latest)
tag=$(jq -r .tag_name <<< "$release")
version=$(tr + . <<< "${tag#v}")
current=$(sed -n 's/^PKG_VERSION:=//p' sonikki/Makefile)
[ "$version" != "$current" ] || exit 0

if [[ ! $version =~ ^[0-9]+(\.[0-9]+)+$ ]]; then
	echo "::error::Concord tag '$tag' does not map to a package version" >&2
	exit 1
fi

expressions=(-e "s/^PKG_VERSION:=.*/PKG_VERSION:=$version/" -e "s/^PKG_RELEASE:=.*/PKG_RELEASE:=1/" -e "s/^CONCORD_TAG:=.*/CONCORD_TAG:=$tag/")
for arch in aarch64 x86_64; do
	asset="concord-v$version-$arch-unknown-linux-musl"
	hash=$(jq -r --arg name "$asset" '.assets[] | select(.name == $name) | .digest // ""' <<< "$release")
	if [[ ! $hash =~ ^sha256:[0-9a-f]{64}$ ]]; then
		echo "::notice::$tag has no $asset yet, trying again on the next run" >&2
		exit 0
	fi
	expressions+=(-e "s/^CONCORD_HASH_$arch:=.*/CONCORD_HASH_$arch:=${hash#sha256:}/")
done

for makefile in sonikki/Makefile luci-app-sonikki/Makefile; do
	sed "${expressions[@]}" "$makefile" > "$makefile.new"
	mv "$makefile.new" "$makefile"
done
echo "$version"
