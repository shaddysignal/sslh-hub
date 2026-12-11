#!/bin/sh
# Check that every action in the workflows is pinned to the commit that its
# version comment names.
#
#   .github/scripts/check-action-pins.sh [WORKFLOW-DIRECTORY]
#
# Every "uses:" line must read
#
#     uses: OWNER/REPO@<40 hex digit commit> # vX.Y.Z
#
# and that commit must be what the tag vX.Y.Z points to in
# https://github.com/OWNER/REPO right now. A commit SHA alone proves little:
# GitHub resolves OWNER/REPO@<sha> for commits that only exist in a fork of
# that repository, and the comment next to the SHA is free text. This check
# ties the two together. It also fails if a tag is later moved to another
# commit upstream. The pinned commit then still runs what was reviewed, but a
# moved release tag is how hijacked actions have been spread, so it is worth
# a look before the next publish.
#
# Needs git and network access to github.com. Actions in this repository
# ("uses: ./...") are not checked.
set -eu

dir=${1:-$(dirname "$0")/../workflows}
status=0

lines=$(cat "$dir"/*.yml "$dir"/*.yaml 2>/dev/null |
    sed -n -E 's/^[[:space:]]*(-[[:space:]]+)?uses:[[:space:]]*//p')
[ -n "$lines" ] || { echo "check-action-pins.sh: no 'uses:' lines found in $dir" >&2; exit 1; }

tag_commit() { # tag_commit OWNER/REPO TAG: print the commit the tag points to
    attempt=1
    while :; do
        if refs=$(timeout 60 git ls-remote "https://github.com/$1" "refs/tags/$2" "refs/tags/$2^{}"); then
            # An annotated tag is listed twice; the "^{}" entry is its commit.
            printf '%s\n' "$refs" | awk -v tag="refs/tags/$2" '
                $2 == tag "^{}" { peeled = $1 }
                $2 == tag       { plain = $1 }
                END { print (peeled != "" ? peeled : plain) }'
            return 0
        fi
        [ "$attempt" -lt 3 ] || return 1
        attempt=$((attempt + 1))
        sleep 5
    done
}

while IFS= read -r spec; do
    case $spec in
        ./*) continue ;;
    esac
    if ! printf '%s\n' "$spec" | grep -Eqx '[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+(/[A-Za-z0-9_./-]+)?@[0-9a-f]{40}[[:space:]]+#[[:space:]]+v[0-9][A-Za-z0-9.-]*[[:space:]]*'; then
        echo "FAIL  not in the form OWNER/REPO@<commit> # vX.Y.Z: $spec"
        status=1
        continue
    fi
    repo=$(printf '%s\n' "$spec" | sed -E 's|^([^/@]+/[^/@]+).*$|\1|')
    sha=$(printf '%s\n' "$spec" | sed -E 's|^[^@]+@([0-9a-f]{40}).*$|\1|')
    tag=$(printf '%s\n' "$spec" | sed -E 's|^.*#[[:space:]]+(v[^[:space:]]+)[[:space:]]*$|\1|')
    if ! commit=$(tag_commit "$repo" "$tag"); then
        echo "FAIL  $repo: could not read the tags from github.com"
        status=1
    elif [ -z "$commit" ]; then
        echo "FAIL  $repo: there is no tag $tag"
        status=1
    elif [ "$commit" != "$sha" ]; then
        echo "FAIL  $repo: pinned to $sha, but tag $tag is commit $commit"
        status=1
    else
        echo "ok    $repo@$sha is $tag"
    fi
done <<EOF
$(printf '%s\n' "$lines" | sort -u)
EOF

exit "$status"
