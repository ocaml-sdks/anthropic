#!/bin/sh
# Regenerate api/ (the Claude API, library anthropic_api) from
# gen/spec/anthropic.json, then format it. The output is committed, so
# that building the packages needs neither the specification nor the
# generator. gen/update-spec.sh fetches a new specification.
set -eu
cd "$(dirname "$0")/.."
dune build ./gen/src/anthropic_gen.exe
rm -rf _api.new
trap 'rm -rf _api.new' EXIT INT TERM
./_build/default/gen/src/anthropic_gen.exe gen/spec/anthropic.json _api.new
JOBS=$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)
find _api.new \( -name '*.ml' -o -name '*.mli' \) -print0 | xargs -0 -P "$JOBS" -n 20 ocamlformat --enable-outside-detected-project -i
rm -rf api
mv _api.new api
