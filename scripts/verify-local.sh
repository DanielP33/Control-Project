#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cert="$repo_root/RedHat/apache/tls/server.crt"

if [[ ! -r "$cert" ]]; then
    echo "Development certificate missing. Generate TLS and start both Compose examples first." >&2
    exit 1
fi

# A just-started container may briefly refuse or reset the connection, return
# no data, time out, or briefly fail the TLS handshake. Retry only these
# transport/startup failures, at most six times.
# HTTP errors and certificate/hostname failures must fail immediately.
# Discard every failed response body and bypass inherited HTTP(S) proxies:
# both endpoints are deliberately loopback-only.
fetch_local() {
    local attempt response status
    for attempt in 1 2 3 4 5 6; do
        if response="$(curl --fail --silent --show-error --noproxy '*' --max-time 10 "$@")"; then
            printf '%s\n' "$response"
            return 0
        else
            status=$?
        fi
        case "$status" in
            7|28|35|52|56) ;;
            *) return "$status" ;;
        esac
        if (( attempt == 6 )); then
            return "$status"
        fi
        echo "Retrying local web endpoint after curl transport/handshake error $status (attempt $((attempt + 1))/6)." >&2
        sleep 1
    done
}

nginx_response="$(fetch_local http://127.0.0.1:8080/)"
[[ "$nginx_response" == *"Control Project | Nginx HTTP"* ]] || {
    echo "Unexpected Nginx response." >&2
    exit 1
}

apache_response="$(fetch_local \
    --resolve localhost:8443:127.0.0.1 --cacert "$cert" https://localhost:8443/)"
[[ "$apache_response" == *"Control Project | Apache HTTPS"* ]] || {
    echo "Unexpected Apache response." >&2
    exit 1
}

echo "PASS: Nginx HTTP and certificate-verified Apache HTTPS"
