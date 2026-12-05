#!/usr/bin/env bash
# Create a Modulus administrator (Manager role) in the production database,
# through a Session Manager tunnel via an osu-modulus container instance.
#
#   ./_docker/aws/admin-user-create.sh --email <address> [--given-name <name>] [--family-name <name>]
#
# `modulus admin create` prompts for the password on this terminal (hidden,
# asked twice) and checks it against the application's password rules; it is
# never an argument or stored anywhere by this script. The command connects as
# the application role, with the connection string from the application
# secret pointed at the tunnel. Needs the Session Manager plugin and
# `pnpm install` done here.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
REPO="$(cd "$AWS_DIR/../.." && pwd)"

DB_STACK="${DB_STACK:-${ECR_REPOSITORY}-db}"
LOCAL_PORT="${LOCAL_PORT:-15432}"
ADMIN_ARGS=()
EMAIL=""
while [ $# -gt 0 ]; do
  case "$1" in
    --email) EMAIL="${2:?--email needs an address}"; ADMIN_ARGS+=(--email "$2"); shift 2 ;;
    --given-name|--family-name) ADMIN_ARGS+=("$1" "${2:?$1 needs a value}"); shift 2 ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
done
[ -n "$EMAIL" ] || { echo "--email is required." >&2; exit 2; }
[ -t 0 ] || { echo "Run this from an interactive terminal; it prompts for the password." >&2; exit 2; }

for tool in session-manager-plugin pg_isready python3; do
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
echo "Creating administrator $EMAIL; choose the password at the prompts."
(cd "$REPO" && pnpm exec modulus admin create "${ADMIN_ARGS[@]}")
