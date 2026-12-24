## 0.1.0 (unreleased)

First release, with openapi-gen 0.1.0.

- `anthropic-api`: the 447 operations of the Claude API, in 25 groups
  (`Messages`, `Models`, `Files`, `Skills`, `User_profiles`, the Admin
  API's `Organizations`, and their beta versions, including those of
  managed agents on Amazon Bedrock), with a type and a jsont codec for
  each of their schemas, generated from the specification that
  Anthropic's Python SDK ships. The 193 operations that need a beta
  feature, such as those of managed agents, send it in `anthropic-beta`,
  before the features given in `?anthropic_beta`.
- `anthropic-api.stream`: a streamed message's events, typed, and the
  message they build, as Anthropic's TypeScript SDK builds it: text and
  thinking piece by piece, a tool's input once its block ends, the
  usage's totals, and an error in the stream raised as an error.
- `anthropic-api-lwt`, `anthropic-api-eio` and `anthropic-api-async`: the
  runners of openapi-gen with the API's base URL, the version header
  `anthropic-version: 2023-06-01`, the key from `ANTHROPIC_API_KEY` in
  `x-api-key`, retries as Anthropic's SDKs make them (409 and every
  method), and a timeout of 10 minutes for each attempt; and `stream` and
  `beta_stream`, which give a streamed message's events as they come and
  the message they build.
- A codec is built when it is first used, so that a program in
  JavaScript or WebAssembly links only the codecs that it uses.
- The runners send their requests with httpc (ocaml-sdks/navette), which
  is openapi-gen's default: a native program needs no backend of its own.
  With Eio, `Openapi_eio.make` takes a switch, which holds the
  connections.
  Plain http only goes to this machine and its local link, unless the
  client is made with `~allow_http:true`, as for a mock server on
  another host.
- `make` sets the members that have only one possible value, such as a
  tool's `type`, takes those with a default, such as a block's `caller`,
  as optional arguments, and takes optional members that may be `null`
  as values (`?properties:j`); a type shared by several schemas is named
  after the shortest of its places (`Create_message_params_tools_item`).
- `anthropic-api.stream` also has `Anthropic_batch`, which decodes a
  message batch's results line by line, and the runners have
  `batch_results` and `beta_batch_results`, which give each result as it
  arrives. `Anthropic_stream.decoder` and `Anthropic_batch.decoder` make
  them decoders for openapi-gen's `stream_with`, which the runners'
  streams are built on.
- `stream`, `beta_stream`, `batch_results` and `beta_batch_results` take a
  `~deadline`, a time limit for the whole call, as openapi-gen's
  `stream_with` does: once it passes, the connection is closed and the
  call fails with `Deadline`.
- `gen/update-spec.sh` and a weekly workflow, which follow the
  specification and open a pull request when it changes.
