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
