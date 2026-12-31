#!/usr/bin/env ash
# Waits until the PostgreSQL server (DB_HOST/DB_PORT/DB_NAME/DB_USER/DB_PASS) accepts connections.
until python3 - <<'PYEOF'
import os
import sys

import psycopg2

try:
    psycopg2.connect(
        dbname=os.environ["DB_NAME"],
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASS"],
        host=os.environ["DB_HOST"],
        port=os.environ.get("DB_PORT") or 5432,
        connect_timeout=3,
    ).close()
except Exception as e:
    msg = " ".join(line.strip() for line in str(e).splitlines() if line.strip())
    print("database not ready:", msg or type(e).__name__, file=sys.stderr)
    sys.exit(1)
PYEOF
do
    sleep 2
done
