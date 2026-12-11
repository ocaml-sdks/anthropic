(** The results of a message batch.

    [Messages.batches_results] answers a batch's results as JSON Lines:
    one JSON object for each request of the batch, a line each, in no
    particular order. A batch can have up to 100,000 requests, so the
    results can be large. The runners' [batch_results] functions decode
    them as they arrive, and most programs need nothing else. This module
    has no I/O, so that a program that reads the response itself, or got
    it whole from [run], can decode it too. *)

type 'a t
(** A reader of results of type ['a]. *)

val results : unit -> Anthropic_api.Message_batch_individual_response.t t
(** A reader for [Messages.batches_results]. *)

val beta_results :
  unit -> Anthropic_api.Beta_message_batch_individual_response.t t
(** A reader for [Beta_messages.batches_results]. *)

val feed : 'a t -> string -> 'a list
(** [feed r chunk] is the results that [chunk], the next piece of the
    response body, completes. A chunk may end anywhere, even within a
    line. It raises [Openapi_runner.Error] with an [Unexpected] error when
    a line is not a result. *)

val finish : 'a t -> 'a list
(** [finish r] is the result on the last line, if the body does not end
    with a newline. *)

val decode : 'a t -> string -> 'a list
(** [decode r body] is the results of a whole body, such as [run] gives:
    [feed] then [finish]. *)

val decoder : 'a t -> ('a, unit) Openapi_runner.Stream.t
(** [decoder r] is [r] as a decoder for the runners' [stream]
    ([Openapi_runner.Stream]): {!feed} and {!finish}. *)
