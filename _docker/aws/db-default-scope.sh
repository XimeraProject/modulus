#!/usr/bin/env bash
# Insert the default scope row into the production database, through a Session
# Manager tunnel via an osu-modulus container instance.
#
#   ./_docker/aws/db-default-scope.sh
#
# A workaround for a bug in the Modulus packages up to 0.13.1: `modulus db
# init` leaves a new database without the default scope row, so a direct
# activity launch fails with "activity scope not found". The package release
# after 0.13.1 ships a release script that inserts the same row on
# `modulus db upgrade`; remove this script once that release is deployed.
#
# Runs one statement, the one the package's own release script uses, as the
# application role, and prints the row count before and after. Safe to re-run:
# an existing row is left alone. Needs the Session Manager plugin and
# `pnpm install` done here.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
REPO="$(cd "$AWS_DIR/../.." && pwd)"

DB_STACK="${DB_STACK:-${ECR_REPOSITORY}-db}"
LOCAL_PORT="${LOCAL_PORT:-15432}"

for tool in session-manager-plugin pg_isready python3 node; do
  command -v "$tool" >/dev/null || { echo "Missing $tool." >&2; exit 1; }
done
[ -d "$REPO/node_modules/@modulus-learning/core" ] || { echo "Run pnpm install first." >&2; exit 1; }

DB_HOST="$(aws cloudformation describe-stacks --stack-name "$DB_STACK" \
  --query "Stacks[0].Outputs[?OutputKey=='WriterEndpoint'].OutputValue" --output text)"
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

# The application's connection string, re-pointed at the tunnel. libpq
# semantics (encrypted, hostname not checked) because the tunnel ends at
# localhost; db-setup.sh verifies the certificate for the real hostname.
aws secretsmanager get-secret-value --secret-id "$SECRET_ARN" \
  --query SecretString --output text >"$WORK/app.json"
python3 -I - "$WORK" "$LOCAL_PORT" <<'PY'
import json, sys
from urllib.parse import urlsplit, urlunsplit
work, port = sys.argv[1:3]
url = json.load(open(f"{work}/app.json")).get("POSTGRES_CONNECTION_STRING")
if not url:
    sys.exit("The application secret has no POSTGRES_CONNECTION_STRING; run db-setup.sh first.")
u = urlsplit(url)
netloc = f"{u.username}:{u.password}@localhost:{port}"
open(f"{work}/url", "w").write(urlunsplit((u.scheme, netloc, u.path, "uselibpqcompat=true&sslmode=require", "")))
PY
rm -f "$WORK/app.json"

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

POSTGRES_CONNECTION_STRING="$(cat "$WORK/url")"
export POSTGRES_CONNECTION_STRING
rm -f "$WORK/url"
(cd "$REPO" && node --input-type=module -e '
import pg from "pg"
const DEFAULT_SCOPE_ID = "00000000-0000-0000-0000-000000000000"
const client = new pg.Client({ connectionString: process.env.POSTGRES_CONNECTION_STRING })
await client.connect()
try {
  const count = async () =>
    (await client.query("SELECT count(*)::int AS n FROM scopes WHERE id = $1", [DEFAULT_SCOPE_ID])).rows[0].n
  console.log("Default scope rows before:", await count())
  const result = await client.query(
    "INSERT INTO scopes (id) VALUES ($1) ON CONFLICT DO NOTHING", [DEFAULT_SCOPE_ID])
  console.log(result.rowCount === 1 ? "Inserted the default scope." : "Already present; nothing inserted.")
  console.log("Default scope rows after:", await count())
} finally {
  await client.end()
}
')
echo "Done."
