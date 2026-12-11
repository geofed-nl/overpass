# geofed Overpass

An [Overpass API](https://wiki.openstreetmap.org/wiki/Overpass_API) for [geofed](https://github.com/geofed-nl/geofed). It holds the Netherlands, but only the OpenStreetMap objects that link to a website. That's what a crawl node asks for when it imports the places of its area (**Index → OpenStreetMap importeren**) or discovers websites.

Why your own:

- **Public instances:** they are shared and often overloaded. They may also refuse a whole User-Agent.
- **Size:** only the objects with a website stay. That's about 60 MB of OSM data out of 1.4 GB, so a small server is enough.
- **Speed:** a municipality takes under a second.

It is the real Overpass API ([wiktorn/overpass-api](https://github.com/wiktorn/Overpass-API)), so any Overpass query works, within this data. In front of it, a small nginx **gate** does two things:

- it only lets requests with a **key** through;
- it limits each key to 30 queries a minute, with bursts of up to 20.

## What it holds

OSM objects (nodes, ways, relations) with a `website`, `contact:website` or `url` tag, with all their tags. Ways and relations come with the nodes they are made of, so `out center` works. There is no metadata (versions, users) and no areas: ask by bounding box, as geofed does.

The data is the [Geofabrik extract of the Netherlands](https://download.geofabrik.de/europe/netherlands.html), filtered with osmium. OSM's minutely diffs can't be used, because they would bring back every object. Instead, `refresh.sh` rebuilds the database weekly from a fresh extract.

## Start

You need a server with Docker and a DNS name pointing at it. The database takes about 5 GB of disk, and Overpass needs little memory for this data.

```bash
git clone https://github.com/geofed-nl/overpass.git /srv/geofed-overpass && cd /srv/geofed-overpass
cp .env.example .env              # fill in OVERPASS_HOST; see below for an existing reverse proxy
cp keys.map.example keys.map      # one key per crawl node, see Keys
./refresh.sh                      # download, filter and build the database (a few minutes)
docker compose up -d
```

Test it:

```bash
curl -H "Authorization: Bearer <key>" https://<OVERPASS_HOST>/api/status
```

### Behind a reverse proxy you already have

When something else already uses ports 80 and 443 (Nginx Proxy Manager, Traefik, …), leave Caddy out and let the gate join the proxy's Docker network. In `.env`:

```bash
# COMPOSE_PROFILES=caddy
COMPOSE_FILE=docker-compose.yml:compose.proxy.yml
PROXY_NETWORK=<the proxy's network>
```

Then point the proxy at `http://geofed-overpass-gate-1:80` for `OVERPASS_HOST`, with HTTPS. Set the proxy's read timeout to at least 330 seconds, so a long query isn't cut off. In Nginx Proxy Manager, add this under **Advanced**:

```nginx
proxy_read_timeout 330s;
```

## Keys

`keys.map` lists who may use the API, one line per key. The name shows in the log instead of the key.

```
"Bearer 3f9c…" vught;
"Bearer 81ab…" boxtel;
```

- **Make a key:** `openssl rand -hex 24`.
- **After a change:** `docker compose restart gate`.
- **Revoke a key:** delete its line.

A crawl node uses it with two settings (geofed's `.env` or environment):

```bash
GEOFED_OVERPASS=https://overpass.geofed.nl/api/interpreter
GEOFED_OVERPASS_KEY=3f9c…
```

## Keep it up to date

Install the weekly refresh as a systemd timer. It runs on Mondays, after Geofabrik's nightly extract.

```bash
sudo cp systemd/geofed-overpass-refresh.* /etc/systemd/system/
sudo systemctl daemon-reload && sudo systemctl enable --now geofed-overpass-refresh.timer
systemctl list-timers geofed-overpass-refresh.timer    # when it runs next
journalctl -u geofed-overpass-refresh                  # what it did
```

What `refresh.sh` does:

- **New extract?** It does nothing when Geofabrik has no newer extract. `--force` rebuilds anyway.
- **Build:** the new database is built next to the old one while Overpass keeps answering.
- **Swap:** stopping Overpass and swapping in the new database takes a few seconds.
- **Failure:** if a build fails, the old database stays and `data/build.log` says why.

## Running it

| | |
|---|---|
| Logs | `docker compose logs -f gate` (who asked what, and the answer) and `docker compose logs -f overpass` |
| Health | `GET /health` answers `ok` without a key, for monitoring |
| Update Overpass | change `OVERPASS_IMAGE` in `.env`, then `./refresh.sh --force && docker compose up -d` |
| Another area | `EXTRACT_URL` in `.env`, any Geofabrik extract (e.g. `europe/belgium-latest.osm.pbf`), then `./refresh.sh --force` |
| More tags | `FILTER` in `.env` (osmium tags-filter expressions), then `./refresh.sh --force` |
| Back up | nothing to back up but `.env` and `keys.map`: the data is rebuilt from OSM |

## License

The setup is EUPL-1.2. The data is © OpenStreetMap contributors, under the [ODbL](https://www.openstreetmap.org/copyright). Anyone using it publicly must say so.
