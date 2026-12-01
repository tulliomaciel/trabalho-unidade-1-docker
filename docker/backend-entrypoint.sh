#!/bin/sh
set -eu

database_identity() {
    python -c 'import os, psycopg2; connection = psycopg2.connect(dbname=os.environ["FLASK_DB_NAME"], user=os.environ["FLASK_DB_USER"], password=os.environ["FLASK_DB_PASSWORD"], host=os.environ["FLASK_DB_HOST"], port=os.environ.get("FLASK_DB_PORT", "5432"), connect_timeout=2); cursor = connection.cursor(); cursor.execute("SELECT pg_postmaster_start_time()::text"); print(cursor.fetchone()[0]); connection.close()' 2>/dev/null
}

interval="${DB_WATCH_INTERVAL:-3}"
max_failures="${DB_WATCH_FAILURES:-2}"

database_id=""
until database_id="$(database_identity)"; do
    echo "PostgreSQL indisponível; aguardando para iniciar o Flask..." >&2
    sleep "$interval"
done

"$@" &
app_pid=$!

terminate() {
    kill -TERM "$app_pid" 2>/dev/null || true
    wait "$app_pid" 2>/dev/null || true
}

trap 'terminate; exit 0' TERM INT

failures=0
while kill -0 "$app_pid" 2>/dev/null; do
    sleep "$interval"

    if current_database_id="$(database_identity)"; then
        if [ "$current_database_id" != "$database_id" ]; then
            echo "Reinício do PostgreSQL detectado; renovando a conexão da aplicação." >&2
            terminate
            exit 1
        fi
        failures=0
    else
        failures=$((failures + 1))
        echo "Falha de conexão com PostgreSQL (${failures}/${max_failures})." >&2

        if [ "$failures" -ge "$max_failures" ]; then
            echo "Reiniciando o container para renovar a conexão da aplicação." >&2
            terminate
            exit 1
        fi
    fi
done

wait "$app_pid"
