#!/usr/bin/env bash
# Regression checks are intended for a fresh Linux CI runner with both local demos
# already running. The tests temporarily replace the checked-out Nginx demo page,
# stop/restart only the two named lab projects, and restore the page on exit.
set -euo pipefail

[[ "${CI:-}" == true ]] || {
    echo "Run the existing verify-local.sh smoke check on a personal host. This regression mutates the CI checkout and lab projects." >&2
    exit 2
}

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

umask 077
tmp="$(mktemp -d)"
nginx_page="$repo_root/Debian/Nginx/html/index.html"
backup="$tmp/nginx-index.html"
cleanup() {
    if [[ -f "$backup" ]]; then
        cp -p -- "$backup" "$nginx_page"
    fi
    rm -rf -- "$tmp"
}
trap cleanup EXIT

nginx=(docker compose -f Debian/Nginx/docker-compose.yaml)
apache=(docker compose -f RedHat/apache/docker-compose.yaml)
cert="$repo_root/RedHat/apache/tls/server.crt"

fail() { echo "FAIL: $*" >&2; exit 1; }
expect_code() {
    local expected="$1"
    shift
    local actual=0
    "$@" >"$tmp/negative.log" 2>&1 || actual=$?
    [[ "$actual" == "$expected" ]] || fail "expected curl exit $expected, got $actual"
}

# Re-run the actual user entrypoint from elsewhere to catch path assumptions.
(cd "$tmp" && bash "$repo_root/scripts/verify-local.sh")
echo "PASS: verifier can run from a different working directory"

nginx_id="$("${nginx[@]}" ps -q nginx)"
apache_id="$("${apache[@]}" ps -q apache)"
[[ -n "$nginx_id" && -n "$apache_id" && "$nginx_id" != "$apache_id" ]] || fail "expected two distinct running containers"

[[ "$(docker inspect --format '{{range (index .NetworkSettings.Ports "80/tcp")}}{{.HostIp}}:{{.HostPort}}{{end}}' "$nginx_id")" == '127.0.0.1:8080' ]] || fail "Nginx binding is not loopback-only"
[[ "$(docker inspect --format '{{range (index .NetworkSettings.Ports "443/tcp")}}{{.HostIp}}:{{.HostPort}}{{end}}' "$apache_id")" == '127.0.0.1:8443' ]] || fail "Apache binding is not loopback-only"
[[ "$(docker inspect --format '{{range .Mounts}}{{if eq .Destination "/usr/share/nginx/html"}}{{.RW}}{{end}}{{end}}' "$nginx_id")" == false ]] || fail "Nginx page mount is not read-only"
[[ "$(docker inspect --format '{{range .Mounts}}{{if eq .Destination "/usr/local/apache2/conf/tls"}}{{.RW}}{{end}}{{end}}' "$apache_id")" == false ]] || fail "Apache TLS mount is not read-only"
nginx_network="$(docker inspect --format '{{range $name, $_ := .NetworkSettings.Networks}}{{$name}}{{end}}' "$nginx_id")"
apache_network="$(docker inspect --format '{{range $name, $_ := .NetworkSettings.Networks}}{{$name}}{{end}}' "$apache_id")"
[[ "$nginx_network" == control-nginx-lab_default ]] || fail "unexpected Nginx project network"
[[ "$apache_network" == control-apache-lab_default ]] || fail "unexpected Apache project network"
echo "PASS: loopback port bindings, read-only mounts and separate Compose networks"

image_id="$(docker inspect --format '{{.Image}}' "$apache_id")"
docker run --rm --network none --entrypoint sh "$image_id" -c '
    test ! -e /usr/local/apache2/conf/tls/server.key &&
    test ! -e /usr/local/apache2/conf/tls/server.crt
'
echo "PASS: generated TLS key and certificate are not present in the built Apache image"

for version in 1.2 1.3; do
    response="$(curl --fail --silent --show-error --noproxy '*' --max-time 10 \
        --cacert "$cert" --resolve localhost:8443:127.0.0.1 \
        --tlsv"$version" --tls-max "$version" https://localhost:8443/)"
    [[ "$response" == *'Control Project | Apache HTTPS'* ]] || fail "unexpected response over TLS $version"
done
echo "PASS: actual Apache HTTPS responds over both TLS 1.2 and TLS 1.3"

# A self-signed certificate with the correct name but a different key is not
# a valid trust anchor for this Apache instance.
mkdir "$tmp/other-cert"
cp RedHat/apache/generate-tls.sh "$tmp/other-cert/"
bash "$tmp/other-cert/generate-tls.sh"
expect_code 60 curl --fail --silent --show-error --noproxy '*' --max-time 10 \
    --cacert "$tmp/other-cert/tls/server.crt" --resolve localhost:8443:127.0.0.1 https://localhost:8443/
expect_code 60 curl --fail --silent --show-error --noproxy '*' --max-time 10 \
    --cacert "$cert" --resolve invalid.invalid:8443:127.0.0.1 https://invalid.invalid:8443/
echo "PASS: a wrong TLS trust anchor and a wrong hostname are both rejected"

# A valid HTTP response with the wrong body must not count as a successful demo.
cp -p -- "$nginx_page" "$backup"
printf '<!doctype html><title>Regression fixture</title><p>Wrong body</p>\n' >"$nginx_page"
if bash scripts/verify-local.sh >"$tmp/negative.log" 2>&1; then
    fail "smoke check accepted an unexpected Nginx response"
fi
grep -Fq 'Unexpected Nginx response.' "$tmp/negative.log"
cp -p -- "$backup" "$nginx_page"
rm -- "$backup"
bash scripts/verify-local.sh
echo "PASS: unexpected HTTP content is rejected; restored response passes"

# Tear down one project at a time and verify the other remains reachable.
"${nginx[@]}" down
if docker inspect "$nginx_id" >/dev/null 2>&1; then fail "Nginx container still exists after down"; fi
expect_code 7 curl --fail --silent --show-error --noproxy '*' --max-time 3 http://127.0.0.1:8080/
curl --fail --silent --show-error --noproxy '*' --max-time 10 --cacert "$cert" \
    --resolve localhost:8443:127.0.0.1 https://localhost:8443/ >/dev/null
"${nginx[@]}" up -d
bash scripts/verify-local.sh
echo "PASS: stopping Nginx does not disrupt Apache; restarted Nginx passes"

"${apache[@]}" down
if docker inspect "$apache_id" >/dev/null 2>&1; then fail "Apache container still exists after down"; fi
expect_code 7 curl --fail --silent --show-error --noproxy '*' --max-time 3 \
    --cacert "$cert" --resolve localhost:8443:127.0.0.1 https://localhost:8443/
curl --fail --silent --show-error --noproxy '*' --max-time 10 http://127.0.0.1:8080/ >/dev/null
if bash scripts/verify-local.sh >"$tmp/negative.log" 2>&1; then
    fail "smoke check accepted an unavailable Apache HTTPS endpoint"
fi
"${apache[@]}" up -d --build
bash scripts/verify-local.sh
echo "PASS: stopping Apache does not disrupt Nginx; unavailable HTTPS rejected; restarted Apache passes"

# Local demo traffic must not depend on external proxy configuration. Use a
# deliberately unreachable loopback proxy to detect accidental proxy routing.
proxy='http://127.0.0.1:1'
env http_proxy="$proxy" https_proxy="$proxy" HTTP_PROXY="$proxy" HTTPS_PROXY="$proxy" \
    ALL_PROXY="$proxy" all_proxy="$proxy" NO_PROXY='' no_proxy='' \
    bash scripts/verify-local.sh
echo "PASS: local verifier works even with an unreachable configured proxy"

echo "PASS: local web-lab regression suite"
