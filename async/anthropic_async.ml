include Openapi_async.Make (Anthropic_api.Api)

let messages_with make ?timeout ?retry ?idempotent ?follow_redirects ?headers
    ?on_response ?on_retry ?credentials ?deadline ?on_event client op =
  stream_with ?timeout ?retry ?idempotent ?follow_redirects ?headers
    ?on_response ?on_retry ?credentials ?deadline ?on_item:on_event
    ~whole:Fun.id client
    (fun () -> Anthropic_stream.decoder (make ()))
    op

let stream ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response
    ?on_retry ?credentials ?deadline ?on_event client op =
  messages_with Anthropic_stream.messages ?timeout ?retry ?idempotent
    ?follow_redirects ?headers ?on_response ?on_retry ?credentials ?deadline
    ?on_event client op

let beta_stream ?timeout ?retry ?idempotent ?follow_redirects ?headers
    ?on_response ?on_retry ?credentials ?deadline ?on_event client op =
  messages_with Anthropic_stream.beta_messages ?timeout ?retry ?idempotent
    ?follow_redirects ?headers ?on_response ?on_retry ?credentials ?deadline
    ?on_event client op

let results_with make ?timeout ?retry ?idempotent ?follow_redirects ?headers
    ?on_response ?on_retry ?credentials ?deadline ~on_result client op =
  stream_with ?timeout ?retry ?idempotent ?follow_redirects ?headers
    ?on_response ?on_retry ?credentials ?deadline ~on_item:on_result client
    (fun () -> Anthropic_batch.decoder (make ()))
    op

let batch_results ?timeout ?retry ?idempotent ?follow_redirects ?headers
    ?on_response ?on_retry ?credentials ?deadline ~on_result client op =
  results_with Anthropic_batch.results ?timeout ?retry ?idempotent
    ?follow_redirects ?headers ?on_response ?on_retry ?credentials ?deadline
    ~on_result client op

let beta_batch_results ?timeout ?retry ?idempotent ?follow_redirects ?headers
    ?on_response ?on_retry ?credentials ?deadline ~on_result client op =
  results_with Anthropic_batch.beta_results ?timeout ?retry ?idempotent
    ?follow_redirects ?headers ?on_response ?on_retry ?credentials ?deadline
    ~on_result client op
