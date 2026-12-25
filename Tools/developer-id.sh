#!/bin/zsh
# Prints the newest valid "Developer ID Application" certificate in the keychain:
#   <SHA-1 hash><tab><name>
# Two can be valid at once, e.g. after Apple changed the name on the account.
# Signing by hash is unambiguous, even if both have the same name.
valid=$(security find-identity -v -p codesigning | awk '/Developer ID Application/{print $2}')
security find-certificate -a -c "Developer ID Application" -p | {
  pem=""
  while IFS= read -r line; do
    pem+="$line"$'\n'
    [[ $line == *"END CERTIFICATE"* ]] || continue
    hash=$(print -r -- "$pem" | /usr/bin/openssl x509 -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')
    start=$(print -r -- "$pem" | /usr/bin/openssl x509 -noout -startdate | sed 's/.*=//')
    name=$(security find-identity -v -p codesigning | awk -F'"' -v h="$hash" 'index($0, h){print $2; exit}')
    pem=""
    [[ $valid == *$hash* ]] || continue
    printf '%s\t%s\t%s\n' "$(LC_ALL=C date -j -u -f '%b %e %T %Y %Z' "$start" +%s)" "$hash" "$name"
  done
} | sort -rn | head -1 | cut -f2-
