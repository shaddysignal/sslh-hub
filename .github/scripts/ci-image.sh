#!/bin/sh
# Print the digest-pinned reference of a CI image.
#
#   .github/scripts/ci-image.sh NAME
#
# NAME is a stage name in .github/ci/images.Dockerfile, for example trivy. The
# script fails unless exactly one stage has that name and its image is pinned
# by a sha256 digest, so a missing or loosened pin stops the pipeline instead
# of letting an action fall back to whatever tag it uses by default.
set -eu

name=${1:?usage: ci-image.sh NAME}
file=${CI_IMAGES_FILE:-$(dirname "$0")/../ci/images.Dockerfile}

refs=$(awk -v name="$name" \
    'toupper($1) == "FROM" && toupper($3) == "AS" && $4 == name && NF == 4 { print $2 }' "$file")

case $(printf '%s\n' "$refs" | grep -c .) in
    1) ;;
    0) echo "ci-image.sh: no image named '$name' in $file" >&2; exit 1 ;;
    *) echo "ci-image.sh: more than one image named '$name' in $file" >&2; exit 1 ;;
esac

if ! printf '%s\n' "$refs" | grep -Eq '^[a-z0-9][a-z0-9./_-]*:[A-Za-z0-9_][A-Za-z0-9_.-]*@sha256:[0-9a-f]{64}$'; then
    echo "ci-image.sh: '$name' is not pinned as name:tag@sha256:<64 hex digits>: $refs" >&2
    exit 1
fi

printf '%s\n' "$refs"
