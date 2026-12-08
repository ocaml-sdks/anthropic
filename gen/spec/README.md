# The specification

`anthropic.json` is the OpenAPI specification of the Claude API that
Anthropic's Python SDK ships for its tests, `scripts/mock-spec.json.gz`
in [anthropics/anthropic-sdk-python](https://github.com/anthropics/anthropic-sdk-python),
decompressed and otherwise unmodified, at the commit that `VERSION`
names. It is Copyright Anthropic, under the
[Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0), like
that SDK. `../update-spec.sh` replaces it with a newer one.
