#!/bin/zsh
# Creates a self-signed code signing certificate "Gklets Local Code Signing" in the
# login keychain (valid for 10 years). build.sh uses it automatically, which keeps the
# app's code identity stable across builds. The private key only lives in the keychain.
set -e
NAME="Gklets Local Code Signing"
# Use macOS' own LibreSSL: the PKCS#12 files of newer OpenSSL versions (e.g. from Homebrew)
# can't be imported into the keychain ("MAC verification failed").
OPENSSL=/usr/bin/openssl
if security find-certificate -c "$NAME" >/dev/null 2>&1; then
  echo "Certificate \"$NAME\" already exists."; exit 0
fi
T=$(mktemp -d /tmp/gklets-cert.XXXX)
trap 'rm -rf "$T"' EXIT
umask 077
cat > "$T/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
subjectKeyIdentifier = hash
CNF
"$OPENSSL" req -x509 -newkey rsa:2048 -nodes -keyout "$T/key.pem" -out "$T/cert.pem" -days 3650 -config "$T/cert.cnf" 2>/dev/null
P=$("$OPENSSL" rand -hex 16)
"$OPENSSL" pkcs12 -export -inkey "$T/key.pem" -in "$T/cert.pem" -name "$NAME" -out "$T/id.p12" -passout pass:$P
security import "$T/id.p12" -k ~/Library/Keychains/login.keychain-db -P "$P" -T /usr/bin/codesign
echo "✅ Certificate \"$NAME\" created – run ./build.sh to sign with it."
