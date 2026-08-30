"""Create mem0's application database if it is not there yet.

Upstream's compose does this from an initdb hook on its own Postgres container.
A managed database has no such hook, so the app service creates it at boot from
the credentials it already holds. Safe to run on every deploy.
"""

import os
import sys
import time

import psycopg
from psycopg import sql

HOST = os.environ.get("POSTGRES_HOST", "postgres")
PORT = os.environ.get("POSTGRES_PORT", "5432")
USER = os.environ.get("POSTGRES_USER", "postgres")
PASSWORD = os.environ.get("POSTGRES_PASSWORD", "postgres")
MAINTENANCE_DB = os.environ.get("POSTGRES_DB", "postgres")
APP_DB = os.environ.get("APP_DB_NAME", "mem0_app")

ATTEMPTS = 30
DELAY_SECONDS = 5


def main() -> int:
    if APP_DB == MAINTENANCE_DB:
        print(f"mem0: APP_DB_NAME and POSTGRES_DB are both {APP_DB}; nothing to create")
        return 0

    dsn = (
        f"host={HOST} port={PORT} user={USER} password={PASSWORD} "
        f"dbname={MAINTENANCE_DB} connect_timeout=10"
    )

    last_error = None
    for attempt in range(1, ATTEMPTS + 1):
        try:
            with psycopg.connect(dsn, autocommit=True) as conn:
                row = conn.execute(
                    "SELECT 1 FROM pg_database WHERE datname = %s", (APP_DB,)
                ).fetchone()
                if row is not None:
                    print(f"mem0: application database {APP_DB} already exists")
                    return 0
                try:
                    conn.execute(
                        sql.SQL("CREATE DATABASE {}").format(sql.Identifier(APP_DB))
                    )
                except psycopg.errors.DuplicateDatabase:
                    # Railway starts the new container while the old one still
                    # runs, so two boots can race here.
                    print(f"mem0: application database {APP_DB} created concurrently")
                    return 0
                print(f"mem0: created application database {APP_DB}")
                return 0
        except Exception as exc:  # noqa: BLE001 - any connect failure is retryable
            last_error = exc
            print(f"mem0: waiting for postgres ({attempt}/{ATTEMPTS}): {exc}")
            if attempt < ATTEMPTS:
                time.sleep(DELAY_SECONDS)

    print(f"mem0: could not reach postgres: {last_error}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
