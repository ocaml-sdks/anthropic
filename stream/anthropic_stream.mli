(** Streamed messages.

    A message created with [stream: true] comes as server-sent events: the
    message without its content ([message_start]), then each content
    block's start, its pieces ([content_block_delta]) and its end, then the
    stop reason and the final usage ([message_delta]), and
    [message_stop]. A stream gives these events, typed, and rebuilds the
    message from them, as a message created without [stream] would be.

    The runners' [stream] functions use it: most programs need nothing
    else. It has no I/O, so that a program that reads the response itself
    can use it too: feed it the chunks of the body as they come. *)

type ('event, 'message) t
(** A stream of events of type ['event], which build a message of type
    ['message]. *)

val messages :
  unit -> (Anthropic_api.Message_stream_event.t, Anthropic_api.Message.t) t
(** A stream for [Messages.create]. *)

val beta_messages :
  unit ->
  (Anthropic_api.Beta_message_stream_event.t, Anthropic_api.Beta_message.t) t
(** A stream for [Beta_messages.create]. *)

val feed : ('event, 'message) t -> string -> 'event list
(** [feed s chunk] is the events that [chunk], the next piece of the
    response body, completes, once added to the message. A chunk may end
    anywhere, even within an event.

    It raises [Openapi_runner.Error] when the stream reports an error, such
    as [overloaded_error], as a [Status] error with the HTTP status of the
    response, 200, and the error's type and message. It raises it too, as
    an [Unexpected] error, when an event's data is not what the
    specification describes, or when a tool's input is not JSON. *)

val finish : ('event, 'message) t -> 'event list
(** [finish s] is the last event, when the body ends without the blank
    line that ends an event. It raises as {!feed}. *)

val add : ('event, 'message) t -> Openapi_runtime.Sse.event -> 'event option
(** [add s e] adds an event that the program cut from the body itself,
    and is that event, typed. [ping] events are dropped. It raises as
    {!feed}. *)

val message : ('event, 'message) t -> 'message
(** [message s] is the message that the events so far build: the whole
    message once [message_stop] has come. Text and thinking grow with each
    piece, and a tool's input is set when its block ends. It raises
    [Openapi_runner.Error] as an [Unexpected] error before [message_start],
    or when the message is not what the specification describes. *)

val stopped : ('event, 'message) t -> bool
(** [stopped s] is whether [message_stop] has come. *)

val final : ('event, 'message) t -> 'message
(** [final s] is the whole message, once the body has ended. It raises
    [Openapi_runner.Error] as {!message} does, and as an [Unexpected]
    error when [message_stop] has not come: the body ended early. *)

val decoder : ('event, 'message) t -> ('event, 'message) Openapi_runner.Stream.t
(** [decoder s] is [s] as a decoder for the runners' [stream]
    ([Openapi_runner.Stream]): {!feed}, {!finish}, and {!final} as its
    result. *)
