#!/bin/sh
# Copy the built image from its archive to the registries, unchanged.
#
#   publish.sh ARCHIVE DIGEST REFERENCE...
#
#   ARCHIVE     the OCI archive the build job produced
#   DIGEST      the image digest the build job reported for it (sha256:...)
#   REFERENCE   where to publish it, as registry/repository:tag; several allowed
#
# Nothing is built here. The archive must hold exactly the image the build job
# reported, every manifest is copied byte for byte, and afterwards each
# reference is read back from its registry and must resolve to DIGEST. So the
# image that was tested and scanned is the image that gets published, and this
# job needs no build tools next to its registry credentials.
#
# Registry logins are read from the file named by REGISTRY_AUTH_FILE, as
# written by "skopeo login --authfile". Needs skopeo, tar, jq and sha256sum.
set -eu

die() { echo "publish.sh: $*" >&2; exit 1; }

[ $# -ge 3 ] || die "usage: publish.sh ARCHIVE DIGEST REFERENCE..."
archive=$1
expected=$2
shift 2

sk() { # sk SUBCOMMAND ARGS...: skopeo, with the login file when one is given
    subcommand=$1
    shift
    if [ -n "${REGISTRY_AUTH_FILE-}" ]; then
        skopeo "$subcommand" --authfile "$REGISTRY_AUTH_FILE" "$@"
    else
        skopeo "$subcommand" "$@"
    fi
}

printf '%s\n' "$expected" | grep -Eqx 'sha256:[0-9a-f]{64}' ||
    die "DIGEST must be sha256:<64 hex digits>, not '$expected'"
actual=$("$(dirname "$0")/oci-archive.sh" digest "$archive")
[ "$actual" = "$expected" ] ||
    die "the archive holds $actual but the build job reported $expected"

for ref; do
    printf '%s\n' "$ref" | grep -Eqx '[a-z0-9][a-z0-9.:-]*/[a-z0-9][a-z0-9._/-]*:[A-Za-z0-9_][A-Za-z0-9_.-]*' ||
        die "not a registry/repository:tag reference: '$ref'"
done

for ref; do
    echo "pushing $ref"
    sk copy --quiet --all --preserve-digests --retry-times 3 \
        "oci-archive:$archive" "docker://$ref"
done

for ref; do
    pushed=$(sk inspect --raw --retry-times 3 "docker://$ref" | sha256sum | cut -d ' ' -f 1)
    [ "sha256:$pushed" = "$expected" ] ||
        die "$ref resolves to sha256:$pushed after the push, expected $expected"
    echo "verified $ref@$expected"
done
