#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
tls_dir="$script_dir/tls"
umask 077

command -v openssl >/dev/null || { echo "OpenSSL 1.1.1+ is required." >&2; exit 1; }

if ! mkdir -m 700 -- "$tls_dir"; then
    echo "Refusing to overwrite an existing TLS directory: $tls_dir" >&2
    exit 1
fi

# Clean only the directory and expected files created by this invocation if
# generation fails or is interrupted. Never remove an existing directory.
complete=0
cleanup() {
    if (( complete == 0 )); then
        rm -f -- "$tls_dir/server.key" "$tls_dir/server.crt" || true
        rmdir -- "$tls_dir" || true
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if ! openssl req -x509 -newkey rsa:2048 -sha256 -nodes -days 30 \
    -subj '/CN=localhost' \
    -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' \
    -addext 'basicConstraints=critical,CA:FALSE' \
    -addext 'keyUsage=critical,digitalSignature,keyEncipherment' \
    -addext 'extendedKeyUsage=serverAuth' \
    -keyout "$tls_dir/server.key" \
    -out "$tls_dir/server.crt"; then
    exit 1
fi

chmod 600 "$tls_dir/server.key"
chmod 644 "$tls_dir/server.crt"
complete=1
echo "Local development TLS files generated in $tls_dir."
