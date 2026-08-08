#!/usr/bin/env bash
#
# Creates a self-signed code-signing identity in the login keychain.
#
# Why this exists: an ad-hoc signature (`codesign -s -`) has no identity for
# macOS to name, so the Accessibility grant is recorded against the binary's
# cdhash instead. That hash changes on every rebuild, which silently invalidates
# the grant and leaves the switch in System Settings showing a decision that no
# longer applies. Signing with a certificate gives the grant something stable to
# point at, and it then survives rebuilds.
#
# Safe to re-run: it creates the identity only if it is missing, and always
# re-checks that codesign is allowed to use the key.

set -euo pipefail

IDENTITY="${1:-ClickTracker Dev}"
KEYCHAIN="${KEYCHAIN:-$HOME/Library/Keychains/login.keychain-db}"

create_identity() {
    local work
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' RETURN

    # A leaf certificate, not a CA, usable only for signing code.
    openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
        -keyout "$work/key.pem" -out "$work/cert.pem" \
        -subj "/CN=$IDENTITY" \
        -addext "basicConstraints=critical,CA:false" \
        -addext "keyUsage=critical,digitalSignature" \
        -addext "extendedKeyUsage=critical,codeSigning" >/dev/null 2>&1

    # The bundle needs a real password: macOS rejects an empty-password PKCS#12
    # with a MAC verification failure. It is a throwaway, used only for the
    # handoff into the keychain a line later.
    local transfer_password
    transfer_password="$(openssl rand -hex 16)"

    openssl pkcs12 -export \
        -inkey "$work/key.pem" -in "$work/cert.pem" \
        -out "$work/identity.p12" -name "$IDENTITY" \
        -passout "pass:$transfer_password"

    security import "$work/identity.p12" -k "$KEYCHAIN" \
        -P "$transfer_password" -T /usr/bin/codesign

    echo "created signing identity: $IDENTITY"
}

# Importing with -T puts codesign on the key's ACL, but macOS gates the key
# behind a second mechanism - the partition list - which the import leaves
# empty. Without this, codesign works once and then fails with
# errSecInternalComponent forever after. Needs the login keychain password.
authorise_codesign() {
    echo "Authorising codesign to use the key."
    echo "macOS will ask for your login keychain password (the one you log in with)."
    security set-key-partition-list \
        -S apple-tool:,apple:,codesign: \
        -s -l "$IDENTITY" \
        "$KEYCHAIN" >/dev/null
}

if security find-identity -p codesigning 2>/dev/null | grep -qF "$IDENTITY"; then
    echo "signing identity already present: $IDENTITY"
else
    create_identity
fi

authorise_codesign
echo "signing identity ready: $IDENTITY"
