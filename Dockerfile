# Unofficial Cloudron package for Fluxer, built on the official single-container image.
# To update Fluxer, bump this tag (and upstreamVersion in CloudronManifest.json).
FROM ghcr.io/fluxerapp/fluxer:2026.1220.165918

USER root
RUN mkdir -p /app/pkg
COPY start.sh /app/pkg/start.sh
RUN chmod 0755 /app/pkg/start.sh

# Set here, not only in start.sh, so `fluxerd` commands in the Cloudron terminal find the instance.
ENV FLUXER_DATA_DIR=/app/data
WORKDIR /app/data
ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["/app/pkg/start.sh"]
