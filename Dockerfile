# There is no syntax directive on purpose: one would make every build download
# and run a Dockerfile frontend image from a tag that can move. Without it the
# frontend built into BuildKit is used, and CI pins BuildKit itself by digest.

# The base image is pinned by digest, so a build cannot silently pick up
# different contents under the same tag. Dependabot proposes digest updates.
FROM alpine:3.24@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf

# sslh ships in Alpine's community repository. apk verifies everything it
# installs against the signing keys inside the pinned base image.
#
# "apk upgrade" keeps the weekly rebuild delivering Alpine's security fixes for
# the packages that are already in the base image, even while the base digest
# above stays the same.
#
# The release branch keeps one major.minor of sslh and only receives security
# rebuilds, so the package is deliberately not pinned to an -rN revision: a
# pinned revision disappears from the mirrors as soon as Alpine rebuilds it,
# which would break scheduled builds.
# hadolint ignore=DL3017,DL3018
RUN apk upgrade --no-cache && apk add --no-cache sslh

COPY --chmod=755 entry.sh /usr/local/bin/entry.sh

LABEL org.opencontainers.image.title="sslh-hub" \
      org.opencontainers.image.description="sslh protocol multiplexer on Alpine Linux: SSH, TLS, OpenVPN, HTTP and more behind one port" \
      org.opencontainers.image.source="https://github.com/shaddysignal/sslh-hub" \
      org.opencontainers.image.licenses="Unlicense"

EXPOSE 443
ENTRYPOINT ["/usr/local/bin/entry.sh"]
