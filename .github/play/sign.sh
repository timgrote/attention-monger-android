#!/usr/bin/env bash
set -euo pipefail
umask 077
: "${UPLOAD_KEY:?Missing Play upload key}" "${UPLOAD_PASSWORD:?Missing key password}"
: "${UPLOAD_ALIAS:?Missing alias}" "${UPLOAD_SHA256:?Missing certificate fingerprint}"
key=$(mktemp)
trap 'rm -f "$key"' EXIT
printf '%s' "$UPLOAD_KEY" | base64 --decode > "$key"
unset UPLOAD_KEY
jarsigner -keystore "$key" -storepass:env UPLOAD_PASSWORD -keypass:env UPLOAD_PASSWORD "$1" "$UPLOAD_ALIAS"
unset UPLOAD_PASSWORD
jarsigner -verify "$1" > /dev/null
actual=$(keytool -J-Duser.language=en -printcert -jarfile "$1" | awk '/SHA256:/{print $2}')
[[ "$actual" == "$UPLOAD_SHA256" ]] || { echo 'Unexpected upload certificate' >&2; exit 1; }
