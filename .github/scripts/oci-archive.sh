#!/bin/sh
# Read the image archive the build writes (docker buildx --output type=oci).
#
#   oci-archive.sh digest ARCHIVE
#       Print the digest of the image in the archive: the multi-platform index
#       that a registry tag will point to. Fails unless the archive holds
#       exactly one image and the index really has the digest it is filed under.
#
#   oci-archive.sh export ARCHIVE PLATFORM DEST NAME:TAG
#       Write one platform's image, for example linux/arm/v7, to DEST in the
#       format "docker load" and the vulnerability scanner read.
#
# Needs tar, jq and sha256sum; export also needs skopeo.
set -eu

die() { echo "oci-archive.sh: $*" >&2; exit 1; }
usage() { die "usage: oci-archive.sh digest ARCHIVE | export ARCHIVE PLATFORM DEST NAME:TAG"; }

[ $# -ge 2 ] || usage
command=$1
archive=$2
[ -f "$archive" ] || die "no such archive: $archive"

case $command in
    digest)
        [ $# -eq 2 ] || usage
        index=$(tar -xOf "$archive" index.json)
        count=$(printf '%s' "$index" | jq '.manifests | length')
        [ "$count" = 1 ] || die "expected exactly one image in $archive, found $count"
        digest=$(printf '%s' "$index" | jq -r '.manifests[0].digest')
        printf '%s\n' "$digest" | grep -Eqx 'sha256:[0-9a-f]{64}' ||
            die "unexpected digest '$digest' in $archive"
        actual=$(tar -xOf "$archive" "blobs/sha256/${digest#sha256:}" | sha256sum | cut -d ' ' -f 1)
        [ "sha256:$actual" = "$digest" ] ||
            die "the image index in $archive does not have the digest it is filed under"
        printf '%s\n' "$digest"
        ;;
    export)
        [ $# -eq 5 ] || usage
        platform=$3
        dest=$4
        name=$5
        # PLATFORM is os/arch or os/arch/variant.
        os=${platform%%/*}
        rest=${platform#*/}
        arch=${rest%%/*}
        variant=
        case $rest in
            */*) variant=${rest#*/} ;;
        esac
        [ -n "$os" ] && [ -n "$arch" ] && [ "$os" != "$platform" ] ||
            die "PLATFORM must look like linux/amd64 or linux/arm/v7, not '$platform'"
        set -- --override-os "$os" --override-arch "$arch"
        [ -z "$variant" ] || set -- "$@" --override-variant "$variant"
        # skopeo refuses to write into an existing docker-archive.
        rm -f "$dest"
        skopeo "$@" copy --quiet "oci-archive:$archive" "docker-archive:$dest:$name"
        ;;
    *)
        usage
        ;;
esac
