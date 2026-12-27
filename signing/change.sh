#!/bin/bash
# usage: OLD=... NEW=... change.sh <encrypted key>
# Replaces the file only after the new copy has been opened and compared.
set -euo pipefail
umask 077
[ ${#NEW} -ge 24 ] || { echo "::error::NEW_SIGNING_PASSPHRASE must be at least 24 characters."; exit 1; }
[ "$NEW" != "$OLD" ] || { echo "::error::The new passphrase is the same as the old one."; exit 1; }
d=$(mktemp -d)
trap 'rm -rf -- "$d"' EXIT
print() { keytool -list -v -alias app -keystore "$1" -storepass:env "$2" 2>/dev/null | grep -m1 'SHA256:'; }
openssl enc -d -aes-256-cbc -pbkdf2 -iter 2000000 -in "$1" -out "$d/old.p12" -pass env:OLD \
  || { echo "::error::SIGNING_PASSPHRASE does not open the key."; exit 1; }
keytool -importkeystore -srckeystore "$d/old.p12" -srcstoretype PKCS12 -srcstorepass:env OLD -srcalias app \
  -destkeystore "$d/new.p12" -deststoretype PKCS12 -deststorepass:env NEW -noprompt
openssl enc -aes-256-cbc -pbkdf2 -iter 2000000 -salt -in "$d/new.p12" -out "$d/new.enc" -pass env:NEW
openssl enc -d -aes-256-cbc -pbkdf2 -iter 2000000 -in "$d/new.enc" -out "$d/check.p12" -pass env:NEW
before=$(print "$d/old.p12" OLD); after=$(print "$d/check.p12" NEW)
[ -n "$before" ] && [ "$before" = "$after" ] || { echo "::error::The key changed; nothing was saved."; exit 1; }
cat "$d/new.enc" > "$1"
echo "Same key, new passphrase. $after"
