# geofed Overpass

An [Overpass API](https://wiki.openstreetmap.org/wiki/Overpass_API) for [geofed](https://github.com/geofed-nl/geofed). It holds the Netherlands, but only the OpenStreetMap objects that link to a website. That's what a crawl node asks for when it imports the places of its area (**Index → OpenStreetMap importeren**).

Why your own:

- **Public instances:** they are shared and often overloaded. They may also refuse a whole User-Agent.
- **Size:** only the objects with a website stay. That's about 60 MB of OSM data out of 1.4 GB, so a small server is enough.
- **Speed:** a municipality takes under a second.

One image, `ghcr.io/geofed-nl/overpass`, holds everything:

- **Overpass:** the real Overpass API ([wiktorn/overpass-api](https://github.com/wiktorn/Overpass-API)), so any Overpass query works within this data.
- **Key check:** only requests with a key are answered, each key within its limit, and the log names the key's owner, never the key.
- **The data:** it builds its database on the first start, then rebuilds it weekly from a fresh extract.

## What it holds

OSM objects (nodes, ways, relations) with a `website`, `contact:website` or `url` tag, with all their tags. Ways and relations come with the nodes they are made of, so `out center` works. There is no metadata (versions, users) and no areas: ask by bounding box, as geofed does.

The data is the [Geofabrik extract of the Netherlands](https://download.geofabrik.de/europe/netherlands.html), filtered with osmium. OSM's minutely diffs can't be used, because they would bring back every object. Instead, the database is rebuilt from the extract.

## Install with Portainer

You need a reverse proxy for HTTPS (Nginx Proxy Manager, Traefik, …) and a DNS name, e.g. `overpass.geofed.nl`. The volume takes about 7 GB, and memory use is small.

1. **Stacks → Add stack**, name it `geofed-overpass`, and choose **Repository**:
   - repository URL `https://github.com/geofed-nl/overpass`, reference `refs/heads/main`;
   - compose path `docker-compose.yml`.

   You can also paste [docker-compose.yml](docker-compose.yml) in the **Web editor**.
2. **Environment variables:**

   | Name | Value |
   |---|---|
   | `PROXY_NETWORK` | the Docker network of your reverse proxy, e.g. `softwarehuis-swarm` |
   | `OVERPASS_KEYS` | one key per crawl node: `vught=<key> boxtel=<key>`. Make a key with `openssl rand -hex 24` |

3. **Deploy the stack.** The first start downloads the extract and builds the database, which takes a few minutes. The log shows `built:` and then `Overpass container ready`. Until then, the container counts as starting.
4. **In the reverse proxy,** forward the DNS name to the container on port 80, with HTTPS:
   - **Swarm:** the container is `geofed-overpass_overpass`.
   - **Compose:** the container is `geofed-overpass-overpass-1`.

   Give long queries time: in Nginx Proxy Manager, add this under **Advanced**:

   ```nginx
   proxy_read_timeout 330s;
   ```

5. **Test it:**

   ```bash
   curl https://overpass.geofed.nl/health                                     # ok
   curl -H "Authorization: Bearer <key>" https://overpass.geofed.nl/api/status
   ```

Without Portainer: `docker compose up -d` (or `docker stack deploy -c docker-compose.yml geofed-overpass`), with the variables in `.env`.

## A crawl node uses it

In the crawl node's settings (its `.env`, or its environment in Portainer):

```bash
GEOFED_OVERPASS=https://overpass.geofed.nl/api/interpreter
GEOFED_OVERPASS_KEY=<its key>
```

## Settings

| Variable | Default | |
|---|---|---|
| `OVERPASS_KEYS` | | who may ask: `name=key` pairs, separated by spaces or commas. Keys are at least 16 letters, digits, `-` or `_`. A change takes effect when the container restarts (in Portainer: **Update the stack**) |
| `OVERPASS_KEYS_FILE` | | the same, read from a file, e.g. a Docker secret (`/run/secrets/overpass_keys`). Can be combined with `OVERPASS_KEYS` |
| `OVERPASS_KEY_RATE` | `30r/m` | how many queries a key may make, per minute (`r/m`) or second (`r/s`), with bursts of up to 20 |
| `REFRESH_DAYS` | `7` | rebuild the database every so many days, from a fresh extract if Geofabrik has one; `0`: never |
| `EXTRACT_URL` | the Netherlands | any Geofabrik extract, e.g. `https://download.geofabrik.de/europe/belgium-latest.osm.pbf`. After a change, force a rebuild (see below) |
| `FILTER` | `nwr/website nwr/contact:website nwr/url` | what is kept: osmium tags-filter expressions |
| `PROXY_NETWORK` | | the reverse proxy's Docker network (only in `docker-compose.yml`) |

## Running it

**The refresh:**
- **When:** the new database is built next to the one in use, while Overpass keeps answering, and the swap takes a second.
- **On failure:** the old database stays and it tries again 6 hours later.
- **Rebuild now:** in Portainer's console of the container, `touch /db/rebuild`. It rebuilds within the hour, even from an unchanged extract.

**Logs:**
- **Each request:** `<time> <key name> "<method> <path>" <status> <bytes> <seconds>`.
- **Lines with `geofed:`:** what the start and the refresh did.

**Health:**
- **Health check:** the container checks its own `/api/status`.
- **Monitoring:** `/health` answers `ok` without a key.

**Update:** a new image (Portainer: **Pull and redeploy**) keeps the volume and its database.

**Back up:** nothing but the stack's variables. The data is rebuilt from OSM.

## Build it yourself

```bash
docker build -t overpass .
```

GitHub Actions builds `ghcr.io/geofed-nl/overpass` from `main` (`latest`) and from version tags (`v1.0.0` → `1.0.0`).

## License

The setup is EUPL-1.2. Overpass API is AGPL-3.0. The data is © OpenStreetMap contributors, under the [ODbL](https://www.openstreetmap.org/copyright). Anyone using it publicly must say so.
