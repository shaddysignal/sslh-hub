#!/bin/sh
# Run the linters, exactly as CI does.
#
#   .github/scripts/lint.sh [hadolint|shellcheck|actionlint|zizmor]...
#
# Without arguments every linter runs. Each one comes from a digest-pinned
# image (see .github/ci/images.Dockerfile) and runs in a container that has no
# network, no capabilities, a read-only root filesystem and a read-only view of
# the repository. A linter that turned hostile could report a wrong result, but
# it could neither change the checkout nor send anything anywhere.
set -eu

cd "$(dirname "$0")/../.."

run() { # run NAME ARGS...
    name=$1; shift
    image=$(.github/scripts/ci-image.sh "$name")
    docker run --rm --network none --read-only --cap-drop ALL \
        --security-opt no-new-privileges \
        -v "$PWD:/repo:ro" -w /repo "$image" "$@"
}

[ $# -gt 0 ] || set -- hadolint shellcheck actionlint zizmor

for linter; do
    echo "# $linter"
    case $linter in
        hadolint)
            run hadolint /bin/hadolint Dockerfile ;;
        shellcheck)
            run shellcheck -s sh entry.sh tests/smoke.sh \
                .github/scripts/check-action-pins.sh .github/scripts/ci-image.sh \
                .github/scripts/dockerhub-overview.sh .github/scripts/lint.sh \
                .github/scripts/oci-archive.sh .github/scripts/publish.sh \
                .github/scripts/repo-settings.sh ;;
        actionlint)
            run actionlint -color ;;
        zizmor)
            # Audits the workflows and dependabot.yml for unpinned actions,
            # script injection, excessive permissions and similar mistakes.
            run zizmor --offline --color always . ;;
        *)
            echo "lint.sh: unknown linter '$linter'" >&2; exit 2 ;;
    esac
done
