#!/usr/bin/env bash
# Create an SES SMTP credential for the installation's SMTP IAM user (created
# by the osu-modulus stack) and write SMTP_USER and SMTP_PASSWORD into the
# application secret, keeping every other key in it. The secret access key and
# the derived SMTP password are never printed; they pass only through a
# private temporary directory that is removed on exit.
#
#   ./_docker/aws/smtp-credentials.sh [--test-to <address>]
#
# --test-to sends one message through SES SMTP with the new credential before
# anything is written, so a credential that cannot authenticate never reaches
# the secret. If any step fails after the key is created, the new key is
# deleted again.
#
# Rotation: an IAM user holds at most two keys. Run this to add the new key,
# redeploy so the tasks read the new secret, then delete the old key with the
# command this script prints.
set -euo pipefail
. "$(dirname "$0")/lib.sh"

SMTP_IAM_USER="${SMTP_IAM_USER:-${ECR_REPOSITORY}-ses-smtp}"
TEST_TO=""
while [ $# -gt 0 ]; do
  case "$1" in
    --test-to) TEST_TO="${2:?--test-to needs an address}"; shift 2 ;;
    -h|--help) sed -n '2,19p' "$0"; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
done

umask 077
WORK="$(mktemp -d)"
NEW_KEY_ID=""
COMMITTED=0
cleanup() {
  rc=$?
  if [ -n "$NEW_KEY_ID" ] && [ "$COMMITTED" != 1 ]; then
    echo "Not completed; deleting the new access key ...${NEW_KEY_ID: -4}." >&2
    aws iam delete-access-key --user-name "$SMTP_IAM_USER" --access-key-id "$NEW_KEY_ID" \
      || echo "Could not delete it; remove it in the IAM console." >&2
  fi
  rm -rf "$WORK"
  exit "$rc"
}
trap cleanup EXIT

# An IAM user can hold two keys; keep room for rotation.
EXISTING="$(aws iam list-access-keys --user-name "$SMTP_IAM_USER" \
  --query 'AccessKeyMetadata[].AccessKeyId' --output text)"
EXISTING_COUNT="$(printf '%s' "$EXISTING" | wc -w | tr -d ' ')"
if [ "$EXISTING_COUNT" -ge 2 ]; then
  echo "$SMTP_IAM_USER already has two access keys. Delete the unused one first." >&2
  exit 1
fi

# Read the current secret first, so nothing is created if it cannot be read.
if aws secretsmanager get-secret-value --secret-id "$SECRET_ARN" \
     --query SecretString --output text >"$WORK/current.json" 2>"$WORK/error.txt"; then
  :
elif grep -q ResourceNotFoundException "$WORK/error.txt"; then
  echo '{}' >"$WORK/current.json"   # the secret exists but has no value yet
else
  cat "$WORK/error.txt" >&2
  exit 1
fi

aws iam create-access-key --user-name "$SMTP_IAM_USER" --output json >"$WORK/key.json"
NEW_KEY_ID="$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["AccessKey"]["AccessKeyId"])' "$WORK/key.json")"
echo "Created access key ...${NEW_KEY_ID: -4} for $SMTP_IAM_USER."

# Derive the SMTP password (SES SMTP credential algorithm, version 4), test it
# if asked, and write the merged secret JSON. Prints key names, never values.
python3 -I - "$WORK" "$AWS_REGION" "$SMTP_HOST" "$SMTP_PORT" "$SYSTEM_EMAIL_FROM_ADDRESS" "$TEST_TO" <<'PY'
import base64, hashlib, hmac, json, smtplib, ssl, sys, time
from email.message import EmailMessage

work, region, host, port, from_addr, test_to = sys.argv[1:7]
key = json.load(open(f"{work}/key.json"))["AccessKey"]

def sign(k: bytes, msg: str) -> bytes:
    return hmac.new(k, msg.encode("utf-8"), hashlib.sha256).digest()

sig = sign(("AWS4" + key["SecretAccessKey"]).encode("utf-8"), "11111111")
for part in (region, "ses", "aws4_request", "SendRawEmail"):
    sig = sign(sig, part)
password = base64.b64encode(bytes([0x04]) + sig).decode("ascii")
user = key["AccessKeyId"]

if test_to:
    msg = EmailMessage()
    msg["From"] = from_addr
    msg["To"] = test_to
    msg["Subject"] = "SES SMTP credential test"
    msg.set_content("Sent through SES SMTP with the new osu-modulus credential.")
    context = ssl.create_default_context()
    # A new IAM key takes a little while to be accepted by SES SMTP.
    for attempt in range(1, 13):
        try:
            if port == "465":
                server = smtplib.SMTP_SSL(host, 465, context=context, timeout=30)
            else:
                server = smtplib.SMTP(host, int(port), timeout=30)
                server.starttls(context=context)
            with server:
                server.login(user, password)
                server.send_message(msg)
            print(f"Test message sent to {test_to} through {host}:{port}.")
            break
        except smtplib.SMTPAuthenticationError:
            if attempt == 12:
                sys.exit("SES SMTP still rejects the new credential after two minutes.")
            time.sleep(10)

raw = open(f"{work}/current.json").read().strip() or "{}"
secret = json.loads(raw)
if not isinstance(secret, dict):
    sys.exit("The application secret is not a JSON object; not changing it.")
secret["SMTP_USER"] = user
secret["SMTP_PASSWORD"] = password
with open(f"{work}/new.json", "w") as f:
    json.dump(secret, f)
print("Secret keys after update:", ", ".join(sorted(secret)))
PY

aws secretsmanager put-secret-value --secret-id "$SECRET_ARN" \
  --secret-string "file://$WORK/new.json" >/dev/null
COMMITTED=1
echo "SMTP_USER and SMTP_PASSWORD written to the application secret."

for old in $EXISTING; do
  echo "After the next deploy, delete the previous key:"
  echo "  aws iam delete-access-key --profile $AWS_PROFILE --user-name $SMTP_IAM_USER --access-key-id $old"
done
