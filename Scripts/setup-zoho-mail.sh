#!/usr/bin/env bash
# Exchange a Zoho Self Client grant code for a refresh token (India DC),
# then store ZOHO_REFRESH_TOKEN (+ optional ZOHO_ACCOUNT_ID) on the Worker.
#
# 1. Open https://api-console.zoho.in/ → your Self Client → Generate Code
#    Scopes: ZohoMail.messages.CREATE,ZohoMail.accounts.READ
# 2. Run: Scripts/setup-zoho-mail.sh '<grant-code>'
set -euo pipefail
cd "$(dirname "$0")/.."

CODE="${1:-}"
if [[ -z "$CODE" ]]; then
  echo "Usage: $0 '<zoho-grant-code>'"
  echo "Generate a code at https://api-console.zoho.in/ (Self Client, ZohoMail scopes)."
  open 'https://api-console.zoho.in/' 2>/dev/null || true
  exit 1
fi

CLIENT_ID=""
CLIENT_SECRET=""
ZOHO_FILE="$(cd "$(dirname "$0")/.." && pwd)/zoho api"
if [[ -f "$ZOHO_FILE" ]]; then
  CLIENT_ID="$(sed -n '1p' "$ZOHO_FILE" | tr -d '[:space:]')"
  CLIENT_SECRET="$(sed -n '2p' "$ZOHO_FILE" | tr -d '[:space:]')"
fi
CLIENT_ID="${ZOHO_CLIENT_ID:-$CLIENT_ID}"
CLIENT_SECRET="${ZOHO_CLIENT_SECRET:-$CLIENT_SECRET}"
if [[ -z "$CLIENT_ID" || -z "$CLIENT_SECRET" ]]; then
  echo "Missing client id/secret. Put them in ./zoho api (line1 id, line2 secret) or env."
  exit 1
fi

RESP="$(curl -sS -X POST 'https://accounts.zoho.in/oauth/v2/token' \
  -d "code=${CODE}" \
  -d "client_id=${CLIENT_ID}" \
  -d "client_secret=${CLIENT_SECRET}" \
  -d 'grant_type=authorization_code')"

REFRESH="$(python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("refresh_token") or "")' <<<"$RESP")"
ACCESS="$(python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("access_token") or "")' <<<"$RESP")"
if [[ -z "$REFRESH" ]]; then
  echo "Could not get refresh_token. Zoho said:"
  echo "$RESP"
  exit 1
fi

printf '%s' "$REFRESH" | npx wrangler secret put ZOHO_REFRESH_TOKEN

ACCOUNT_ID=""
if [[ -n "$ACCESS" ]]; then
  ACCOUNTS="$(curl -sS 'https://mail.zoho.in/api/accounts' -H "Authorization: Zoho-oauthtoken ${ACCESS}")"
  ACCOUNT_ID="$(python3 -c '
import json,sys
d=json.load(sys.stdin)
items=d.get("data") or d.get("accounts") or []
pick=None
for a in items:
  email=(a.get("primaryEmailAddress") or a.get("emailAddress") or "").lower()
  if email=="support@notchpanel.com" or email.endswith("@notchpanel.com"):
    pick=a; break
if not pick and items: pick=items[0]
print((pick or {}).get("accountId") or (pick or {}).get("account_id") or "")
' <<<"$ACCOUNTS")"
fi

if [[ -n "$ACCOUNT_ID" ]]; then
  printf '%s' "$ACCOUNT_ID" | npx wrangler secret put ZOHO_ACCOUNT_ID
  echo "Stored ZOHO_ACCOUNT_ID=$ACCOUNT_ID"
else
  echo "Refresh token stored. Account id will be resolved at send time."
fi

# Keep local copy for rebuilds (gitignored)
{
  echo "$CLIENT_ID"
  echo "$CLIENT_SECRET"
  echo "$REFRESH"
  [[ -n "$ACCOUNT_ID" ]] && echo "$ACCOUNT_ID"
} > "zoho api"
echo "Updated ./zoho api and Worker secrets."
