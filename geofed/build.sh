#!/bin/bash
# Build an Overpass database from the OpenStreetMap extract, keeping only the objects that link
# to a website (and the nodes their ways and relations are made of, so `out center` works).
#
#   build.sh DIR            download the extract if Geofabrik has a newer one, then build into DIR
#   build.sh DIR --if-new   the same, but exit 3 without building when the extract hasn't changed
set -eo pipefail

target=$1
EXTRACT_URL=${EXTRACT_URL:-https://download.geofabrik.de/europe/netherlands-latest.osm.pbf}
FILTER=${FILTER:-nwr/website nwr/contact:website nwr/url}
X=/db/extract
log() { echo "$(date '+%F %T') geofed: $*"; }
mkdir -p "$X"

# 1. the extract, only when Geofabrik has a newer one (If-Modified-Since our copy)
log "extract: $EXTRACT_URL"
rm -f "$X/download.part"
since=()
[[ -s "$X/source.osm.pbf" ]] && since=(-z "$X/source.osm.pbf")
curl -sSfL -R "${since[@]}" -o "$X/download.part" "$EXTRACT_URL"
if [[ -s "$X/download.part" ]]; then
	mv "$X/download.part" "$X/source.osm.pbf"
	log "extract: new, $(du -h "$X/source.osm.pbf" | cut -f1)"
else
	rm -f "$X/download.part"
	if [[ "${2:-}" == "--if-new" ]]; then
		log "extract: unchanged"
		exit 3
	fi
fi

# 2. only the objects with a website: seconds, tens of MB instead of over a GB
log "filter: $FILTER"
# shellcheck disable=SC2086 # FILTER is a list of expressions
osmium tags-filter -O -o "$X/filtered.osm.pbf" "$X/source.osm.pbf" $FILTER
version=$(osmium fileinfo -e -g data.timestamp.last "$X/filtered.osm.pbf")

# 3. the database
log "build: $target (data of $version)"
rm -rf "$target"
mkdir -p "$target"
# relations crossing the border miss their members outside the extract: Overpass says so for
# each (thousands of lines); counted instead, so the log stays readable
osmium cat -f osm -o - "$X/filtered.osm.pbf" |
	/app/bin/update_database --db-dir="$target/" --version="$version" \
		--compression-method=gz --map-compression-method=gz --flush-size=16 2>&1 |
	tr '\r' '\n' | awk '/^compute_geometry:/ { n++; next } /[a-z]/ { print } END { if (n) print n " members outside the extract (relations crossing the border)" }'
cp -R /app/etc/rules "$target"
chown -R overpass:overpass "$target"
echo "$version" >"$X/version"
log "built: $(du -sh "$target" | cut -f1)"
