# OCaml bindings for the Claude API

This repository lets you use Anthropic's Claude API from OCaml:

- **Every operation**, in modules such as
  `Anthropic_api.Messages`, `Anthropic_api.Models` and
  `Anthropic_api.Files`, their beta versions (`Anthropic_api.Beta_messages`
  and so on) and the Admin API (`Anthropic_api.Organizations`),
  generated from Anthropic's OpenAPI specification with its
  documentation.
- **Streamed messages**: the events as they come, and the message they
  build.

One client sends them, with Lwt, Eio or Async, natively or, with Lwt, in
JavaScript and WebAssembly. It retries failed requests as Anthropic's
own SDKs do, and waits up to 10 minutes for an answer.

The generator, the runtime and the runners are a separate project,
[openapi-gen](https://github.com/ocaml-sdks/openapi-gen).

## Getting started

The packages are not released yet. Pin them from this repository, from
openapi-gen, and from navette, whose httpc sends the requests:

<!-- $MDX skip -->
```sh
for p in navette-kit navette-wire httpc httpd navette-lwt navette-eio navette-async; do
  opam pin add -n $p.0.1 git+https://github.com/ocaml-sdks/navette.git
done
opam pin add -n git+https://github.com/ocaml-sdks/openapi-gen.git
opam pin add -n git+https://github.com/ocaml-sdks/anthropic.git
opam install anthropic-api-lwt
```

### A first message

This program asks Claude a question and prints the answer. Its `dune`
file:

<!-- $MDX skip -->
```dune
(executable
 (name main)
 (libraries anthropic-api anthropic-api-lwt lwt.unix))
```

and `main.ml`:

```ocaml
module A = Anthropic_api

let question text =
  A.Input_message_union.make ~role:(User (A.User_input_message.make ~content:(String text) ())) ()

let () =
  let client = Anthropic_lwt.Client.from_env () in
  let op =
    A.Messages.create
      ~body:
        (A.Messages.Create_message_params.make ~model:"claude-opus-5-5" ~max_tokens:1024
           ~messages:[ question "Why is the sky blue? Two sentences." ]
           ())
      ()
  in
  let m = Lwt_main.run (Anthropic_lwt.run client op) in
  List.iter (fun (b : A.Content_block.t) -> match b.type_ with Text t -> print_endline t.text | _ -> ()) m.content
```

`A.Messages.create` describes the request, and `Anthropic_lwt.run`
sends it and decodes the answer, an `A.Message.t`. The answer's
`content` is a list of blocks: text, but also thinking or a call to one
of your tools, each a case of `A.Content_block.t`.

`Client.from_env` reads your key in `ANTHROPIC_API_KEY`. Set
`ANTHROPIC_LOG=debug` to see each request on stderr, without the key.
`ANTHROPIC_LOG=trace` also prints the bodies of requests and responses, the
first 4 KB of each. They hold whatever the API exchanges, secrets
included, so use `trace` to debug, not in logs that others read.

### Streaming the answer

A long answer takes a while. Ask for it as a stream, with `~stream:true`,
and `Anthropic_lwt.stream` gives each event as it comes: here, the text,
printed piece by piece. It returns the whole message once the stream
ends, as `run` would have:

```ocaml
let ask client text =
  let print (e : A.Message_stream_event.t) =
    (match e.type_ with
    | Content_block_delta { delta = { type_ = Text_delta t }; _ } -> print_string t.text
    | _ -> ());
    Lwt.return_unit
  in
  let op =
    A.Messages.create
      ~body:
        (A.Messages.Create_message_params.make ~model:"claude-opus-5-5" ~max_tokens:4096 ~stream:true
           ~messages:[ question text ] ())
      ()
  in
  Anthropic_lwt.stream ~on_event:print client op
```

A tool's input comes in pieces of JSON too, and the message has it once
its block ends. If the API reports an error in the middle of the stream,
such as `overloaded_error`, the promise fails with that error.
`Anthropic_lwt.beta_stream` does the same for `A.Beta_messages.create`.

### Errors, retries and timeouts

A failure raises `Anthropic_lwt.Error`, whose argument says what went
wrong: `Status` for an error the API answered, with its type, such as
`not_found_error`, and its message; `Rate_limited` for a rate limit once
retries are spent; `Transport` when no answer came. `Openapi_runner.pp_error`
prints them:

```ocaml
let model_name client id =
  Lwt.catch
    (fun () -> Lwt.map (fun (m : A.Model_info.t) -> m.display_name) (Anthropic_lwt.run client (A.Models.get ~model_id:id ())))
    (function
      | Anthropic_lwt.Error e -> Lwt.return (Format.asprintf "%s: %a" id Openapi_runner.pp_error e)
      | e -> Lwt.fail e)
```

Requests are retried after a network error, a 408, a 409, a 429 or a
5xx, as Anthropic's SDKs do. They wait as long as the API asks, up to a
minute; a request asked to wait longer fails at once with
`Rate_limited`. Each
attempt may take 10 minutes; `Client.make ~timeout` changes that, and
`Client.with_ ~timeout` gives a copy of a client another timeout for
some calls. A stream's timeout is the longest wait for its
next piece.

### Message batches

A batch sends many messages at once, at half the price, and ends within
24 hours. `A.Messages.batches_create` sends
the batch, and `A.Messages.batches_retrieve` says when it has ended.
Its results come as one line of JSON for each request, in no particular
order, and there can be many. `Anthropic_lwt.batch_results` decodes them
as they arrive and gives each to a function of yours:

```ocaml
let print_results client id =
  Anthropic_lwt.batch_results client (A.Messages.batches_results ~message_batch_id:id ())
    ~on_result:(fun (r : A.Message_batch_individual_response.t) ->
      (match r.result.type_ with
      | Succeeded s -> Printf.printf "%s: %d output tokens\n" r.custom_id s.message.usage.output_tokens
      | Errored _ | Canceled | Expired | Other _ -> Printf.printf "%s: no message\n" r.custom_id);
      Lwt.return_unit)
```

Each result names the request it answers with the `custom_id` you gave
it. `Anthropic_batch.decode` decodes results that you have read
yourself, such as the whole response from `Anthropic_lwt.run`.

### Lists, beta features and the Admin API

The operations that list things, such as `A.Models.list`, return a page
at a time. `Anthropic_lwt.all` follows the pages, and
`Anthropic_lwt.items` gives the items as a lazy sequence:

```ocaml
let models client =
  Lwt.map (List.map (fun (m : A.Model_info.t) -> m.id)) (Anthropic_lwt.all client (A.Models.list ()))
```

Beta features have modules of their own, such as `A.Beta_messages`. An
operation that works only with a beta feature, such as those of managed
agents in `A.Beta_sessions`, names it in the `anthropic-beta` header
itself; `?anthropic_beta` adds others. The
Admin API, in `A.Organizations` and `A.Beta_organizations`, needs an
admin key, `sk-ant-admin...`, in `ANTHROPIC_API_KEY`.

The modules whose names have `Bedrock`, such as `A.Beta_bedrock_sessions`,
are for Claude's managed agents on Amazon Bedrock. Anthropic's Python
SDK sends them to `https://bedrock-mantle.REGION.api.aws/anthropic`,
with a Bedrock API key as a bearer token, or signed with AWS
credentials. The runners do not sign requests. With a key,
`Anthropic_lwt.Client.make ~base_url (Openapi_runner.Token key)` should
do, but this has not been tried.

### With Eio or Async

`anthropic-api-eio` and `anthropic-api-async` have the same functions,
in `Anthropic_eio` and `Anthropic_async`. With Eio, a client needs a
switch, which holds its connections, the network and a clock:

```ocaml
let eio_models () =
  Eio_main.run @@ fun env ->
  Eio.Switch.run @@ fun sw ->
  let conn = Openapi_eio.make ~sw ~net:(Eio.Stdenv.net env) ~clock:(Eio.Stdenv.clock env) () in
  let client = Anthropic_eio.Client.from_env conn in
  List.iter (fun (m : A.Model_info.t) -> print_endline m.id) (Anthropic_eio.all client (A.Models.list ()))
```

## The packages

| Package | What it has |
|---|---|
| `anthropic-api` | The operations and their types, with no I/O; `anthropic-api.stream`, which rebuilds a message from its events |
| `anthropic-api-lwt` | The runner for Lwt. Natively, it sends the requests with httpc; link `openapi-lwt-js` in JavaScript |
| `anthropic-api-eio` | The runner for Eio (OCaml 5.1 or later) |
| `anthropic-api-async` | The runner for Async (OCaml 5.1 or later) |

## Working on the bindings

`api/` is generated, and committed so that building the packages needs
neither the specification nor the generator:

- `gen/gen-api.sh` regenerates it from `gen/spec/anthropic.json`, with
  the front end `gen/src/anthropic_gen.ml`, which holds what the
  specification does not say: the key's header, the version header, the
  retries and the timeout.
- `gen/update-spec.sh` fetches the latest specification, which
  Anthropic's Python SDK ships, regenerates `api/` and lists what
  changed. A weekly workflow runs it and opens a pull request when
  something changed.

Development uses a checkout of openapi-gen, linked as `openapi-gen`:

<!-- $MDX skip -->
```sh
git clone https://github.com/ocaml-sdks/openapi-gen.git ../openapi-gen
ln -s ../openapi-gen openapi-gen
dune build
dune test
```

The checks:

- `checks/stream/run.sh` sends streamed messages, and asks for a batch's
  results, through the three runners to a local stand-in for the API,
  with no key and no network.
- `checks/live/models_check.exe` asks the API for its models and for
  the sessions of managed agents, and counts a message's tokens, none of
  which is billed.
- `checks/live/stream_check.exe` streams three short messages, which
  costs a few hundred tokens of Claude Haiku.
- `checks/live/files_batch_check.exe` uploads, reads and deletes a small
  file, then sends a batch of two short messages to Claude Haiku, reads
  its results and deletes it. A batch may take a while: after 30 minutes
  the check stops and prints the batch's ID, which a second run takes to
  resume.

## License

ISC, for the code of this repository. Anthropic's specification, in
`gen/spec/`, is Copyright Anthropic, under the Apache License 2.0; see
[gen/spec/README.md](gen/spec/README.md).
