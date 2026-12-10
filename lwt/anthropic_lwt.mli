(** Send the Claude API's operations with Lwt.

    This is the runner of [Openapi_lwt], made for the Claude API
    ({!Anthropic_api.Api}): its functions return Lwt promises, and
    [Openapi_lwt.S] documents them. The API's settings come with it: the
    base URL [https://api.anthropic.com], the version header
    [anthropic-version: 2023-06-01], retries as Anthropic's own SDKs make
    them, and a timeout of 10 minutes for each attempt, since a message can
    take that long. {!Client.from_env} reads a key in [ANTHROPIC_API_KEY]
    and a base URL in [ANTHROPIC_BASE_URL], and [ANTHROPIC_LOG=debug] logs
    every request on stderr.

    The program links one backend: [openapi-lwt-curl] or
    [openapi-lwt-cohttp] natively, or [openapi-lwt-js], which uses
    [fetch], when compiled with js_of_ocaml or wasm_of_ocaml. *)

include Openapi_lwt.S

(** {1 Streamed messages} *)

val stream :
  ?timeout:float ->
  ?retry:retry ->
  ?idempotent:bool ->
  ?follow_redirects:bool ->
  ?headers:(string * string) list ->
  ?on_response:(status:int -> headers:(string * string) list -> unit) ->
  ?on_retry:(attempt:int -> delay:float -> Openapi_runner.error -> unit) ->
  ?credentials:bool ->
  ?deadline:float ->
  ?on_event:(Anthropic_api.Message_stream_event.t -> unit Lwt.t) ->
  Client.t ->
  Anthropic_api.Message.t Openapi_runtime.op ->
  Anthropic_api.Message.t Lwt.t
(** [stream client op] sends [op], from [Messages.create] with [stream]
    set to [true] in its parameters, and is the message that its events
    build. [on_event] gets each event as it comes, such as the pieces of
    text, and the promise waits for it before reading on.

    The request is retried as {!val-run}'s until the response starts, but
    not once events have come. The promise fails with {!Error} if the
    stream reports an error, such as [overloaded_error], or if it ends
    before [message_stop] ({!Anthropic_stream.feed}). [timeout] applies to
    each wait for the next piece of the body, so that a long answer can
    take as long as it needs while it keeps coming. [deadline] limits the
    whole call, in seconds: once it passes, the connection is closed and
    the call fails with {!Openapi_runner.constructor-Deadline}. There is
    none by default.

    Without [stream] in its parameters, the answer is the whole message at
    once: [stream] gives it too, without events. *)

val beta_stream :
  ?timeout:float ->
  ?retry:retry ->
  ?idempotent:bool ->
  ?follow_redirects:bool ->
  ?headers:(string * string) list ->
  ?on_response:(status:int -> headers:(string * string) list -> unit) ->
  ?on_retry:(attempt:int -> delay:float -> Openapi_runner.error -> unit) ->
  ?credentials:bool ->
  ?deadline:float ->
  ?on_event:(Anthropic_api.Beta_message_stream_event.t -> unit Lwt.t) ->
  Client.t ->
  Anthropic_api.Beta_message.t Openapi_runtime.op ->
  Anthropic_api.Beta_message.t Lwt.t
(** [beta_stream client op] is {!stream} for [Beta_messages.create]. *)

(** {1 Results of message batches} *)

val batch_results :
  ?timeout:float ->
  ?retry:retry ->
  ?idempotent:bool ->
  ?follow_redirects:bool ->
  ?headers:(string * string) list ->
  ?on_response:(status:int -> headers:(string * string) list -> unit) ->
  ?on_retry:(attempt:int -> delay:float -> Openapi_runner.error -> unit) ->
  ?credentials:bool ->
  ?deadline:float ->
  on_result:(Anthropic_api.Message_batch_individual_response.t -> unit Lwt.t) ->
  Client.t ->
  string Openapi_runtime.op ->
  unit Lwt.t
(** [batch_results ~on_result client op] sends [op], from
    [Messages.batches_results], and gives [on_result] each result of the
    batch as it arrives, without holding the whole response, which can be
    large. The promise waits for [on_result] before reading on, and fails
    with {!Error} if a line is not a result ({!Anthropic_batch.feed}).
    [timeout] applies to each wait for the next piece of the body, and
    [deadline], if given, to the whole call, as for {!val-stream}.

    [run client op] gives the whole response instead, which
    {!Anthropic_batch.decode} decodes. *)

val beta_batch_results :
  ?timeout:float ->
  ?retry:retry ->
  ?idempotent:bool ->
  ?follow_redirects:bool ->
  ?headers:(string * string) list ->
  ?on_response:(status:int -> headers:(string * string) list -> unit) ->
  ?on_retry:(attempt:int -> delay:float -> Openapi_runner.error -> unit) ->
  ?credentials:bool ->
  ?deadline:float ->
  on_result:(Anthropic_api.Beta_message_batch_individual_response.t -> unit Lwt.t) ->
  Client.t ->
  string Openapi_runtime.op ->
  unit Lwt.t
(** [beta_batch_results ~on_result client op] is {!batch_results} for
    [Beta_messages.batches_results]. *)
