#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cert="$repo_root/RedHat/apache/tls/server.crt"

if [[ ! -r "$cert" ]]; then
    echo "Development certificate missing. Generate TLS and start both Compose examples first." >&2
    exit 1
fi

nginx_response="$(curl --fail --silent --show-error --max-time 10 \
    --retry 5 --retry-connrefused --retry-delay 1 http://127.0.0.1:8080/)"
[[ "$nginx_response" == *"Control Project | Nginx HTTP"* ]] || {
    echo "Unexpected Nginx response." >&2
    exit 1
}

apache_response="$(curl --fail --silent --show-error --max-time 10 \
    --retry 5 --retry-connrefused --retry-delay 1 \
    --resolve localhost:8443:127.0.0.1 --cacert "$cert" https://localhost:8443/)"
[[ "$apache_response" == *"Control Project | Apache HTTPS"* ]] || {
    echo "Unexpected Apache response." >&2
    exit 1
}

echo "PASS: Nginx HTTP and certificate-verified Apache HTTPS"
