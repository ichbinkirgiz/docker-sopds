# SOPDS as a stack (SOPDS + PostgreSQL)

In this branch PostgreSQL is **not** part of the SOPDS image any more. `docker-compose.yml` starts two containers:

| Service | Image | Content |
|---|---|---|
| `db` | `postgres:17-alpine` | PostgreSQL, data in `PGDATA_PATH` |
| `sopds` | built from the `Dockerfile` (Python 3.12, Alpine 3.24) | SOPDS, scanner, nginx |

## Quick start (new installation)

```
cp .env.example .env        # adjust LIBRARY_PATH, DB_PASS, TIME_ZONE, ...
docker compose up -d --build
```

The web interface is available on port `SOPDS_PORT` (default 8001). On the first start with an empty database
the administrator account from `SOPDS_SU_NAME` / `SOPDS_SU_PASS` is created and the language and the library path
are stored. Afterwards these variables are ignored, change the settings in `/admin/constance/config/`.

To build another branch of ichbinkirgiz/sopds set `SOPDS_REF` in `.env` (or `--build-arg SOPDS_REF=...`).

## Moving an existing installation (single container with built-in PostgreSQL 14)

1. Export the database from the old container (it must still be running, replace `OLD` by its name):

   ```
   docker exec OLD pg_dump -U postgres -Fc --no-owner --no-privileges sopds > sopds.dump
   ```

2. Stop the old container, then start **only the database** of the stack:

   ```
   docker stop OLD
   docker compose up -d db
   ```

3. Import the dump into the new, still empty database (before the `sopds` container has ever started):

   ```
   docker compose exec -T db pg_restore -U sopds -d sopds --no-owner --no-privileges --exit-on-error < sopds.dump
   ```

4. Start SOPDS. It migrates the database (the settings table is converted) and skips the first-start setup, because
   the imported database is already configured:

   ```
   docker compose up -d --build
   ```

Keep the old PostgreSQL folder and `sopds.dump` until everything works.

## Notes

* A database counts as configured as soon as `SOPDS_ROOT_LIB` is stored in it (see `scripts/start.sh`).
  It no longer depends on a marker file inside the container.
* `MIGRATE=True` (default) runs `manage.py migrate` on every start.
* Behind an HTTPS reverse proxy set `CSRF_TRUSTED_ORIGINS`, e.g. `https://sopds.example.org`.
* A macvlan network (own IP in the LAN) can be configured in `docker-compose.yml`, see the commented block.
* PostgreSQL major upgrades (17 -> 18, ...) need a dump and restore, the data folder is not compatible between major versions.
