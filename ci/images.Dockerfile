# Container images the CI pipeline runs, pinned by digest.
#
# This file is never built. It names every image in one place, in a format
# Dependabot keeps up to date. .github/scripts/ci-image.sh looks an image up
# here by its stage name; the workflow and .github/scripts/lint.sh get every
# image reference from that script and from nowhere else.
#
# It lives outside .github/ on purpose: GitHub refuses Dependabot changes under
# .github/ for every ecosystem except github-actions, so docker updates for a
# file there fail with "invalid or unauthorized changes".
#
# A tag can be pointed at different contents at any time; a digest cannot. The
# tag stays next to the digest only so that people and Dependabot can tell
# which release the digest belongs to.

# Linters. They run without network access on a read-only copy of the repository.
FROM hadolint/hadolint:v2.15.1@sha256:32dac94127fd60b7b7e3fbfc65e1383b9b5e25c9bfd7b8536de7a539fe68a12d AS hadolint
FROM koalaman/shellcheck:v0.11.0@sha256:61862eba1fcf09a484ebcc6feea46f1782532571a34ed51fedf90dd25f925a8d AS shellcheck
FROM rhysd/actionlint:1.7.12@sha256:b1934ee5f1c509618f2508e6eb47ee0d3520686341fec936f3b79331f9315667 AS actionlint
FROM ghcr.io/zizmorcore/zizmor:1.32.0@sha256:3014cc8f68f663935f69b3c3e0e41f5ce102b268d97db13db0f62208747f860d AS zizmor

# Vulnerability scanner. The only thing it is given is the image under test.
FROM aquasec/trivy:0.76.2@sha256:8f6bb947dbc528902e11f2f5be52f7b519f6a39d5d148f41166f2040499768fb AS trivy

# Build toolchain: the BuildKit daemon, the QEMU emulators for the ARM builds
# (installed by a privileged container) and the SBOM generator.
FROM moby/buildkit:v0.35.1@sha256:baf6138eb8c37644800c7c913fba051e840ebb9ba13eaf92d92ef9a1712d0b4c AS buildkit
FROM tonistiigi/binfmt:qemu-v10.2.3@sha256:400a4873b838d1b89194d982c45e5fb3cda4593fbfd7e08a02e76b03b21166f0 AS binfmt
FROM docker/buildkit-syft-scanner:1.12.1@sha256:873a7458c3c8ac8e32c7b796c10e1600b07b963d2aa000a72a2d97aaaa2d6315 AS sbom
