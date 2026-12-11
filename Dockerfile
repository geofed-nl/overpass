# An Overpass API for geofed: the Netherlands, only the OpenStreetMap objects that link to a
# website, behind a key. Built on wiktorn/overpass-api; see README.md.
FROM docker.io/wiktorn/overpass-api:v0.7.62.11

ENV OVERPASS_MODE=init \
    OVERPASS_META=no \
    OVERPASS_USE_AREAS=false \
    OVERPASS_STOP_AFTER_INIT=false \
    EXTRACT_URL=https://download.geofabrik.de/europe/netherlands-latest.osm.pbf \
    FILTER="nwr/website nwr/contact:website nwr/url" \
    REFRESH_DAYS=7 \
    REFRESH_CHECK=3600 \
    OVERPASS_KEY_RATE=30r/m

COPY geofed/ /geofed/
RUN chmod 755 /geofed/*.sh \
    && cp /geofed/nginx.conf.template /etc/nginx/nginx.conf.template \
    && mkdir -p /docker-entrypoint-initdb.d \
    && ln -s /geofed/start.sh /docker-entrypoint-initdb.d/50-geofed.sh \
    && cat /geofed/supervisord.conf >>/etc/supervisor/conf.d/supervisord.conf

# the first start downloads and builds the database before Overpass answers: give it time
HEALTHCHECK --start-period=60m --interval=1m --timeout=10s --retries=3 \
    CMD curl -fsS http://localhost/api/status >/dev/null || exit 1

ARG OVERPASS_COMMIT=unknown
LABEL org.opencontainers.image.source=https://github.com/geofed-nl/overpass \
      org.opencontainers.image.description="Overpass API for geofed: the Netherlands, only the OSM objects with a website" \
      org.opencontainers.image.licenses=EUPL-1.2 \
      org.opencontainers.image.revision=$OVERPASS_COMMIT

VOLUME /db
EXPOSE 80
