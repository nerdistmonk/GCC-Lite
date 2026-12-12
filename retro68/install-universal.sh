#!/bin/bash
# Install Apple's Universal Interfaces into this Retro68 toolchain and make
# them the active interfaces (in place of the bundled Multiversal ones).
#
# usage: install-universal.sh <HFS disk image>
#
# The image must be a raw HFS volume (or a disk with an HFS partition) holding
# an "Interfaces&Libraries" folder, such as MPW 3.5 GM's. Disk Copy/NDIF images
# must be converted to raw HFS first. Uses the toolchain's own hfsutils.
#
# The copy loop is the one in Retro68's install-universal-interfaces.sh; the
# conversion is Retro68's interfaces-and-libraries.sh (68K only).
set -e

HERE=$(cd "$(dirname "$0")" && pwd -P)
PREFIX=$(dirname "$HERE")
export PATH="$PREFIX/bin:$PATH"

IMG=${1:?usage: $0 <HFS disk image>}
[ -r "$IMG" ] || { echo "cannot read $IMG" >&2; exit 1; }

TMP=$(mktemp -d)
trap 'humount >/dev/null 2>&1 || true; rm -rf "$TMP"' EXIT

hmount "$IMG" >/dev/null
HFSDIR=$(hls -R | grep -a 'Interfaces&Libraries:$' | head -1)
[ -n "$HFSDIR" ] || { echo "no Interfaces&Libraries folder on $IMG" >&2; exit 1; }
echo "Copying $HFSDIR"

DEST=$TMP/InterfacesAndLibraries
mkdir -p "$DEST"
while IFS= read -r LINE; do
	if [[ $LINE == :* ]]; then
		HFSPATH=$LINE
		UNIXPATH="$DEST/$(echo "${HFSPATH#"$HFSDIR"}" | sed 's#:#/#g')"
		mkdir -p "$UNIXPATH"
	elif [[ -n $LINE && $LINE != *: ]]; then
		if [[ $HFSPATH == *SharedLibraries: ]]; then
			hcopy -m "$HFSPATH$LINE" "$UNIXPATH$LINE.bin"
		else
			hcopy -r "$HFSPATH$LINE" "$UNIXPATH$LINE"
		fi
	fi
done < <(hls -FR1 "$HFSDIR")
humount >/dev/null

"$HERE/interfaces-and-libraries.sh" "$PREFIX" "$DEST" true false false
echo "Universal Interfaces installed in $PREFIX/universal and linked."
