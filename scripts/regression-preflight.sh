#!/usr/bin/env bash
# Exercises the actual TLS generator and verifier in isolated temporary directories.
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
umask 077
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

lab="$tmp/lab"
mkdir -p "$lab/RedHat/apache" "$lab/scripts"
cp "$repo_root/RedHat/apache/generate-tls.sh" "$lab/RedHat/apache/"
cp "$repo_root/scripts/verify-local.sh" "$lab/scripts/"

if bash "$lab/scripts/verify-local.sh" >"$tmp/negative.log" 2>&1; then
    echo "FAIL: verifier unexpectedly succeeded without a development certificate." >&2
    exit 1
fi
grep -Fq 'Development certificate missing.' "$tmp/negative.log"
echo "PASS: missing development certificate rejected before any HTTP request"

# Run the real generator from outside the copied lab to exercise path handling.
(cd "$tmp" && bash "$lab/RedHat/apache/generate-tls.sh")
tls="$lab/RedHat/apache/tls"
[[ "$(stat -c '%a' "$tls")" == 700 ]]
[[ "$(stat -c '%a' "$tls/server.key")" == 600 ]]
[[ "$(stat -c '%a' "$tls/server.crt")" == 644 ]]
openssl pkey -in "$tls/server.key" -check -noout
openssl x509 -in "$tls/server.crt" -noout -checkend 86400
openssl verify -purpose sslserver -verify_hostname localhost -CAfile "$tls/server.crt" "$tls/server.crt"
openssl verify -purpose sslserver -verify_ip 127.0.0.1 -CAfile "$tls/server.crt" "$tls/server.crt"
# Compare public keys without printing the private key or its contents.
openssl x509 -in "$tls/server.crt" -pubkey -noout >"$tmp/cert.pub"
openssl pkey -in "$tls/server.key" -pubout >"$tmp/key.pub"
cmp "$tmp/cert.pub" "$tmp/key.pub"
echo "PASS: generated TLS files, restricted key permissions, matching keys and localhost/IP trust"

# Confirm refusal protects both existing files byte-for-byte.
cp "$tls/server.key" "$tmp/saved.key"
cp "$tls/server.crt" "$tmp/saved.crt"
if bash "$lab/RedHat/apache/generate-tls.sh" >"$tmp/negative.log" 2>&1; then
    echo "FAIL: generator unexpectedly replaced an existing TLS directory." >&2
    exit 1
fi
grep -Fq 'Refusing to overwrite' "$tmp/negative.log"
cmp "$tmp/saved.key" "$tls/server.key"
cmp "$tmp/saved.crt" "$tls/server.crt"
echo "PASS: existing TLS directory refused without changing key or certificate"

# Simulate an OpenSSL error after both output files have been partially written.
# The actual generator must clean up its newly created directory on failure.
error_dir="$tmp/error"
mkdir -p "$error_dir/bin"
cp "$repo_root/RedHat/apache/generate-tls.sh" "$error_dir/"
cat >"$error_dir/bin/openssl" <<'STUB'
#!/usr/bin/env bash
while (($#)); do
    case "$1" in
      -keyout|-out) shift; printf 'incomplete output\n' >"$1" ;;
    esac
    shift
done
exit 9
STUB
chmod +x "$error_dir/bin/openssl"
if PATH="$error_dir/bin:$PATH" bash "$error_dir/generate-tls.sh" >"$tmp/negative.log" 2>&1; then
    echo "FAIL: generator unexpectedly succeeded after OpenSSL failed." >&2
    exit 1
fi
[[ ! -e "$error_dir/tls" ]]
echo "PASS: simulated OpenSSL failure removes incomplete TLS files"

# Simulate a termination signal after OpenSSL has created partial output.
# The generator's EXIT cleanup must run even when the child is interrupted.
signal_dir="$tmp/signal"
mkdir -p "$signal_dir/bin"
cp "$repo_root/RedHat/apache/generate-tls.sh" "$signal_dir/"
cat >"$signal_dir/bin/openssl" <<'STUB'
#!/usr/bin/env bash
while (($#)); do
    case "$1" in
      -keyout|-out) shift; printf 'incomplete output\n' >"$1" ;;
    esac
    shift
done
kill -TERM "$PPID"
exit 15
STUB
chmod +x "$signal_dir/bin/openssl"
signal_status=0
PATH="$signal_dir/bin:$PATH" bash "$signal_dir/generate-tls.sh" >"$tmp/negative.log" 2>&1 || signal_status=$?
[[ "$signal_status" == 143 ]]
[[ ! -e "$signal_dir/tls" ]]
echo "PASS: interrupted certificate generation removes its incomplete output"

# Mock curl only here, to make transient error handling deterministic instead of
# relying on live container startup timing. The main workflow still exercises
# the unmodified user entrypoint against real services.
mock_bin="$tmp/mock-bin"
mock_state="$tmp/mock-state"
mkdir "$mock_bin" "$mock_state"
cat >"$mock_bin/curl" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
endpoint=''
bypass=0
while (($#)); do
    case "$1" in
      --noproxy) shift; [[ "$1" == '*' ]] && bypass=1 ;;
      http://127.0.0.1:8080/) endpoint=nginx ;;
      https://localhost:8443/) endpoint=apache ;;
    esac
    shift
done
[[ "$bypass" == 1 && -n "$endpoint" ]] || exit 90
counter="$MOCK_CURL_STATE/$endpoint"
count=0
if [[ -f "$counter" ]]; then read -r count < "$counter"; fi
count=$((count + 1))
printf '%s\n' "$count" >"$counter"

case "$MOCK_CURL_MODE:$endpoint:$count" in
  transient:nginx:1) exit 56 ;;
  transient:nginx:2) exit 52 ;;
  transient:nginx:3) exit 28 ;;
  transient:nginx:4) exit 7 ;;
  transient:apache:1) exit 35 ;;
  transient:apache:2) exit 56 ;;
  partial:nginx:1) echo 'Control Project | Nginx HTTP'; exit 56 ;;
  partial:nginx:2) echo 'Wrong body'; exit 0 ;;
  certificate:apache:*) exit 60 ;;
  http:nginx:*) exit 22 ;;
  exhausted:nginx:*) exit 56 ;;
esac
if [[ "$endpoint" == nginx ]]; then
    echo 'Control Project | Nginx HTTP'
else
    echo 'Control Project | Apache HTTPS'
fi
STUB
chmod +x "$mock_bin/curl"

run_mock() {
    local mode="$1" expected="$2" actual=0
    rm -f -- "$mock_state/nginx" "$mock_state/apache"
    PATH="$mock_bin:$PATH" MOCK_CURL_STATE="$mock_state" MOCK_CURL_MODE="$mode" \
        bash "$lab/scripts/verify-local.sh" >"$tmp/mock.log" 2>&1 || actual=$?
    [[ "$actual" == "$expected" ]] || {
        echo "FAIL: mock curl scenario $mode expected $expected, got $actual" >&2
        cat "$tmp/mock.log" >&2
        exit 1
    }
}

run_mock transient 0
[[ "$(cat "$mock_state/nginx")" == 5 && "$(cat "$mock_state/apache")" == 3 ]]
grep -Fq 'PASS: Nginx HTTP and certificate-verified Apache HTTPS' "$tmp/mock.log"
echo "PASS: refused, reset, empty, timed-out and startup TLS-handshake failures are retried"

run_mock partial 1
[[ "$(cat "$mock_state/nginx")" == 2 ]]
grep -Fq 'Unexpected Nginx response.' "$tmp/mock.log"
echo "PASS: partial response from failed request cannot satisfy a later body check"

run_mock certificate 60
[[ "$(cat "$mock_state/nginx")" == 1 && "$(cat "$mock_state/apache")" == 1 ]]
echo "PASS: certificate errors fail immediately without retrying"

run_mock http 22
[[ "$(cat "$mock_state/nginx")" == 1 && ! -e "$mock_state/apache" ]]
echo "PASS: HTTP errors fail immediately without retrying"

run_mock exhausted 56
[[ "$(cat "$mock_state/nginx")" == 6 && ! -e "$mock_state/apache" ]]
echo "PASS: transport retries stop at six attempts and preserve failure status"
