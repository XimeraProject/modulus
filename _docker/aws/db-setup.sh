#!/usr/bin/env bash
# One-time database setup for the osu-modulus-db cluster, run from an operator
# machine through a Session Manager tunnel (the database is not public):
#
#   1. opens a port forward via an osu-modulus container instance;
#   2. as the RDS-managed master user, creates the application login role and
#      makes it owner of the database and its public schema;
#   3. writes POSTGRES_CONNECTION_STRING (sslmode=verify-full) into the
#      application secret, keeping every other key in it;
#   4. checks that the server certificate verifies against the RDS CA bundle
#      the image ships, for the cluster's real hostname;
#   5. runs `modulus db init` as the application role, unless the schema is
#      already current.
#
#   ./_docker/aws/db-setup.sh
#
# Safe to re-run: an existing role is reused with the password already in the
# secret, and an initialised schema is left alone. Passwords are never printed.
# Needs the AWS CLI Session Manager plugin, psql, and `pnpm install` done here.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
REPO="$(cd "$AWS_DIR/../.." && pwd)"

DB_STACK="${DB_STACK:-${ECR_REPOSITORY}-db}"
APP_ROLE="${APP_ROLE:-osu_modulus_app}"
LOCAL_PORT="${LOCAL_PORT:-15432}"
CA_BUNDLE="$REPO/_docker/app/rds-global-bundle.pem"

for tool in session-manager-plugin psql pg_isready python3 node; do
  command -v "$tool" >/dev/null || { echo "Missing $tool." >&2; exit 1; }
done
[ -d "$REPO/node_modules/@modulus-learning/core" ] || { echo "Run pnpm install first." >&2; exit 1; }

out() {
  aws cloudformation describe-stacks --stack-name "$DB_STACK" \
    --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue" --output text
}
DB_HOST="$(out WriterEndpoint)"
MASTER_SECRET="$(out MasterSecretArn)"
DB_NAME="$(aws rds describe-db-clusters --db-cluster-identifier "$(out ClusterIdentifier)" \
  --query 'DBClusters[0].DatabaseName' --output text)"
INSTANCE="$(aws ec2 describe-instances \
  --filters "Name=tag:aws:autoscaling:groupName,Values=${ECR_REPOSITORY}-ecs" \
            "Name=instance-state-name,Values=running" \
  --query 'Reservations[0].Instances[0].InstanceId' --output text)"
[ "$INSTANCE" != "None" ] || { echo "No running container instance to tunnel through." >&2; exit 1; }

umask 077
WORK="$(mktemp -d)"
TUNNEL_PID=""
cleanup() {
  rc=$?
  [ -n "$TUNNEL_PID" ] && kill "$TUNNEL_PID" 2>/dev/null || true
  rm -rf "$WORK"
  exit "$rc"
}
trap cleanup EXIT

# Current application secret (empty object if it has no value yet).
if aws secretsmanager get-secret-value --secret-id "$SECRET_ARN" \
     --query SecretString --output text >"$WORK/app.json" 2>"$WORK/error.txt"; then :
elif grep -q ResourceNotFoundException "$WORK/error.txt"; then echo '{}' >"$WORK/app.json"
else cat "$WORK/error.txt" >&2; exit 1; fi

echo "Opening a tunnel to $DB_HOST through $INSTANCE on localhost:$LOCAL_PORT"
aws ssm start-session --target "$INSTANCE" \
  --document-name AWS-StartPortForwardingSessionToRemoteHost \
  --parameters "host=$DB_HOST,portNumber=5432,localPortNumber=$LOCAL_PORT" \
  >"$WORK/tunnel.log" 2>&1 &
TUNNEL_PID=$!
for _ in $(seq 1 30); do
  pg_isready -q -h localhost -p "$LOCAL_PORT" && break
  kill -0 "$TUNNEL_PID" 2>/dev/null || { cat "$WORK/tunnel.log" >&2; exit 1; }
  sleep 1
done
pg_isready -q -h localhost -p "$LOCAL_PORT" || { echo "Tunnel did not come up." >&2; exit 1; }

# Master credentials, for this script's psql calls only. The tunnel ends at
# localhost, so psql encrypts without hostname verification (sslmode=require);
# step 4 verifies the certificate properly.
aws secretsmanager get-secret-value --secret-id "$MASTER_SECRET" \
  --query SecretString --output text >"$WORK/master.json"
PGUSER="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["username"])' "$WORK/master.json")"
PGPASSWORD="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["password"])' "$WORK/master.json")"
export PGUSER PGPASSWORD PGHOST=localhost PGPORT="$LOCAL_PORT" PGDATABASE="$DB_NAME" PGSSLMODE=require
rm -f "$WORK/master.json"

ROLE_EXISTS="$(psql -X -tAc "SELECT 1 FROM pg_roles WHERE rolname = '$APP_ROLE'")"

# Decide the application password: new for a new role, else from the secret.
python3 -I - "$WORK" "$APP_ROLE" "$DB_HOST" "$DB_NAME" "${ROLE_EXISTS:-0}" <<'PY'
import json, secrets, sys
from urllib.parse import urlsplit, unquote
work, role, host, db, exists = sys.argv[1:6]
app = json.load(open(f"{work}/app.json"))
current = app.get("POSTGRES_CONNECTION_STRING")
if exists == "1":
    if not current or unquote(urlsplit(current).username or "") != role:
        sys.exit(f"Role {role} exists but the secret has no connection string for it; "
                 "reset its password by hand or drop the role, then re-run.")
    password = unquote(urlsplit(current).password or "")
    print(f"Role {role} exists; reusing the password from the secret.")
else:
    if current:
        sys.exit(f"The secret already has POSTGRES_CONNECTION_STRING but role {role} "
                 "does not exist; refusing to overwrite it.")
    password = secrets.token_urlsafe(32)   # URL-safe: no escaping needed
    app["POSTGRES_CONNECTION_STRING"] = (
        f"postgres://{role}:{password}@{host}:5432/{db}?sslmode=verify-full")
    json.dump(app, open(f"{work}/app-new.json", "w"))
open(f"{work}/password", "w").write(password)
PY

if [ "${ROLE_EXISTS:-0}" != 1 ]; then
  echo "Creating role $APP_ROLE and giving it the $DB_NAME database"
  # SQL goes over stdin so the password is not in any process argument list.
  python3 -I -c '
import sys
role, db, pw = sys.argv[1], sys.argv[2], open(sys.argv[3]).read()
print("\\set ON_ERROR_STOP on")
print("BEGIN;")
print(f"CREATE ROLE {role} LOGIN PASSWORD \x27{pw}\x27;")
# PostgreSQL 16+: the creating role must be a member to hand over ownership.
print(f"GRANT {role} TO CURRENT_USER;")
print(f"ALTER DATABASE {db} OWNER TO {role};")
print(f"ALTER SCHEMA public OWNER TO {role};")
print("COMMIT;")
' "$APP_ROLE" "$DB_NAME" "$WORK/password" | psql -X -q
  aws secretsmanager put-secret-value --secret-id "$SECRET_ARN" \
    --secret-string "file://$WORK/app-new.json" >/dev/null
  echo "POSTGRES_CONNECTION_STRING written to the application secret."
fi

echo "Checking the server certificate against the image's RDS CA bundle"
(cd "$REPO" && DB_TLS_HOST="$DB_HOST" DB_TLS_CA="$CA_BUNDLE" node --input-type=module -e '
import { readFileSync } from "node:fs"
import tls from "node:tls"
import pg from "pg"
// pg sets the TLS server name from host (localhost through the tunnel), so the
// identity check is pointed at the cluster hostname explicitly. The chain is
// still verified against the bundle (rejectUnauthorized).
const client = new pg.Client({
  host: "localhost", port: Number(process.env.PGPORT), database: process.env.PGDATABASE,
  user: process.env.PGUSER, password: process.env.PGPASSWORD,
  ssl: {
    ca: readFileSync(process.env.DB_TLS_CA, "utf8"),
    rejectUnauthorized: true,
    checkServerIdentity: (_host, cert) => tls.checkServerIdentity(process.env.DB_TLS_HOST, cert),
  },
})
await client.connect()
const { rows } = await client.query("SELECT version()")
console.log("TLS verified for", process.env.DB_TLS_HOST, "-", rows[0].version.split(",")[0])
await client.end()
')

# `modulus db` as the application role, through the tunnel (libpq semantics:
# encrypted, hostname not checked, since the tunnel ends at localhost).
POSTGRES_CONNECTION_STRING="postgres://${APP_ROLE}:$(cat "$WORK/password")@localhost:${LOCAL_PORT}/${DB_NAME}?uselibpqcompat=true&sslmode=require"
export POSTGRES_CONNECTION_STRING
unset PGPASSWORD
if (cd "$REPO" && pnpm exec modulus db status); then
  echo "Schema already current; nothing to initialise."
else
  echo "Running modulus db init as $APP_ROLE"
  (cd "$REPO" && pnpm exec modulus db init)
fi
echo "Done."
