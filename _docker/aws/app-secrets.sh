#!/usr/bin/env bash
# Fill in the rest of the application secret: generated installation keys
# (`modulus keys generate`: SESSION_SECRET, API_JWT_*, LTI_JWKS_*) and empty
# placeholders for settings this installation does not use yet (S3_*, and
# OAUTH_* until sign-in with GitHub or Google is enabled).
#
#   ./_docker/aws/app-secrets.sh
#
# Only keys that are absent are added; existing values are never replaced.
# That matters for the LTI keys: Canvas registrations hold LTI_JWKS_PUBLIC_KEY
# and its key ID, so regenerating them breaks every registration. To replace a
# value deliberately, remove that key from the secret first. Values are never
# printed, only key names.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
REPO="$(cd "$AWS_DIR/../.." && pwd)"
[ -d "$REPO/node_modules/@modulus-learning/core" ] || { echo "Run pnpm install first." >&2; exit 1; }

umask 077
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if aws secretsmanager get-secret-value --secret-id "$SECRET_ARN" \
     --query SecretString --output text >"$WORK/current.json" 2>"$WORK/error.txt"; then :
elif grep -q ResourceNotFoundException "$WORK/error.txt"; then echo '{}' >"$WORK/current.json"
else cat "$WORK/error.txt" >&2; exit 1; fi

(cd "$REPO" && pnpm exec modulus keys generate) >"$WORK/generated.env"

python3 -I - "$WORK" <<'PY'
import json, re, sys
work = sys.argv[1]
secret = json.loads(open(f"{work}/current.json").read().strip() or "{}")
if not isinstance(secret, dict):
    sys.exit("The application secret is not a JSON object; not changing it.")

generated = {}
for line in open(f"{work}/generated.env"):
    m = re.match(r"^([A-Z][A-Z0-9_]*)=(.*)$", line.rstrip("\n"))
    if m:
        generated[m.group(1)] = m.group(2)
expected = {"SESSION_SECRET", "API_JWT_PRIVATE_KEY", "API_JWT_PUBLIC_KEY",
            "LTI_JWKS_KEY_ID", "LTI_JWKS_PRIVATE_KEY", "LTI_JWKS_PUBLIC_KEY"}
if set(generated) != expected or not all(generated.values()):
    sys.exit("Unexpected output from `modulus keys generate`; not changing the secret.")

placeholders = dict.fromkeys([
    "S3_ACCESS_KEY_ID", "S3_SECRET_ACCESS_KEY",
    "OAUTH_GITHUB_CLIENT_ID", "OAUTH_GITHUB_CLIENT_SECRET",
    "OAUTH_GOOGLE_CLIENT_ID", "OAUTH_GOOGLE_CLIENT_SECRET",
], "")

# The JWT and LTI key pairs belong together: add a pair only if both halves
# (and, for LTI, the key ID) are absent, so a half-present pair is not mixed.
groups = [
    ["SESSION_SECRET"],
    ["API_JWT_PRIVATE_KEY", "API_JWT_PUBLIC_KEY"],
    ["LTI_JWKS_KEY_ID", "LTI_JWKS_PRIVATE_KEY", "LTI_JWKS_PUBLIC_KEY"],
]
added, kept = [], []
for group in groups:
    present = [k for k in group if k in secret]
    if not present:
        for k in group:
            secret[k] = generated[k]
        added += group
    elif len(present) == len(group):
        kept += group
    else:
        sys.exit(f"Secret has only part of {group}: {present}. Fix it by hand; not changing anything.")
for k, v in placeholders.items():
    if k in secret:
        kept.append(k)
    else:
        secret[k] = v
        added.append(k + " (empty)")

json.dump(secret, open(f"{work}/new.json", "w"))
open(f"{work}/changed", "w").write("1" if added else "0")
print("Added:", ", ".join(added) or "nothing")
print("Kept:", ", ".join(kept) or "nothing")
print("All keys:", ", ".join(sorted(secret)))
PY

if [ "$(cat "$WORK/changed")" = 1 ]; then
  aws secretsmanager put-secret-value --secret-id "$SECRET_ARN" \
    --secret-string "file://$WORK/new.json" >/dev/null
  echo "Application secret updated."
else
  echo "Nothing to add; the secret is unchanged."
fi
