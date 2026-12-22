#!/bin/bash
set -euo pipefail
project="linkport-test-$$"
dc() { docker compose -p "$project" "$@"; }
trap 'dc down -v' EXIT
dc up -d
for n in {1..15}; do if dc exec -T linkport /linkport health; then break; fi; sleep 1; done
pair=$(dc exec -T linkport /linkport pair)
test "${pair%%:*}" = LP1
test "$(curl -ks -o /dev/null -w '%{http_code}' https://127.0.0.1:18788/v1/control)" = 401
status() { curl -kfsS https://127.0.0.1:18788/v1/control -H "Authorization: Bearer ${pair##*:}" -d '{"Action":"status"}' | grep -q '"Authorized":false'; }
status
test "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18787/test)" = 404
dc exec -T linkport /engine --help | grep 'Telegram Downloader'
dc restart
sleep 2
test "$pair" = "$(dc exec -T linkport /linkport pair)"
status
