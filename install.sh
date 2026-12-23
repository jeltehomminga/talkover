#!/bin/bash
# SPDX-FileCopyrightText: 2026 The TalkOver contributors
# SPDX-License-Identifier: Apache-2.0
# Installs TalkOver from a release on GitHub, for a Mac without Homebrew. It downloads the release's tarball,
# checks it against the release's sha256, unpacks it in ~/.local/share/talkover/<version> and links
# ~/.local/bin/talkover to it. It asks for no sudo and changes nothing outside those two folders; another
# version stays where it is. TalkOver also needs Xcode 27.2 or later and a simulator runtime of iOS 27.2 or
# later: talkover doctor checks them. For Android it needs no Xcode, but the Android SDK and a JDK 17 or later.
#
#   bash install.sh                     the latest release
#   bash install.sh --version v0.7.0    another one
set -euo pipefail

usage="Usage: bash install.sh [--version v0.7.0]   (the latest release without --version)"
releases=https://github.com/jeltehomminga/talkover/releases
download=${TALKOVER_DOWNLOAD:-$releases/download} # the checks in ios/test-run.sh point it at a folder: file://…

fail() {
  echo "$1" >&2
  exit 1
}

tag=
if [[ ${1-} == --version && -n ${2-} && $# == 2 ]]; then
  tag=v${2#v}
elif [[ $# != 0 ]]; then
  fail "$usage"
fi
if [[ -z $tag ]]; then
  # GitHub sends releases/latest on to the page of the latest release's tag.
  tag=$(curl -fsSIL -o /dev/null -w '%{url_effective}' "$releases/latest") || fail "GitHub cannot be reached: $releases"
  tag=${tag##*/}
fi
[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "No release of TalkOver found, or not a version: $tag"$'\n'"$usage"

version=${tag#v}
name=talkover-$version.tar.gz
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
echo "Downloading TalkOver $version."
curl -fsSL -o "$temp/$name" "$download/$tag/$name" && curl -fsSL -o "$temp/$name.sha256" "$download/$tag/$name.sha256" ||
  fail "TalkOver $tag cannot be downloaded from $download/$tag/"
want=$(cut -d ' ' -f 1 < "$temp/$name.sha256")
have=$(shasum -a 256 "$temp/$name" | cut -d ' ' -f 1)
[[ $have == "$want" ]] || fail "The tarball does not match its sha256 checksum. Nothing is installed."

mkdir "$temp/unpacked"
tar -xzf "$temp/$name" -C "$temp/unpacked"
[[ -x $temp/unpacked/talkover-$version/bin/talkover ]] || fail "The tarball holds no talkover-$version/bin/talkover."
share=$HOME/.local/share/talkover
mkdir -p "$share" "$HOME/.local/bin"
rm -rf "${share:?}/$version"
mv "$temp/unpacked/talkover-$version" "$share/$version"
ln -sfn "$share/$version/bin/talkover" "$HOME/.local/bin/talkover"
echo "TalkOver $version is in $share/$version, and the command talkover in $HOME/.local/bin."

case :$PATH: in
  *:$HOME/.local/bin:*) echo "Next: talkover doctor" ;;
  *)
    echo "$HOME/.local/bin is not on your PATH. Add this line to ~/.zshrc, open a new terminal, then run talkover doctor:"
    echo "  export PATH=\"\$HOME/.local/bin:\$PATH\""
    ;;
esac
