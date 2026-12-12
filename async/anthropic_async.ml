include Openapi_async.Make (Anthropic_api.Api)

let messages_with make ?deadline ?on_event client op =
  stream_with ?deadline ?on_item:on_event ~whole:Fun.id client
    (fun () -> Anthropic_stream.decoder (make ()))
    op

let stream ?deadline ?on_event client op =
  messages_with Anthropic_stream.messages ?deadline ?on_event client op

let beta_stream ?deadline ?on_event client op =
  messages_with Anthropic_stream.beta_messages ?deadline ?on_event client op

let results_with make ?deadline ~on_result client op =
  stream_with ?deadline ~on_item:on_result client
    (fun () -> Anthropic_batch.decoder (make ()))
    op

let batch_results ?deadline ~on_result client op =
  results_with Anthropic_batch.results ?deadline ~on_result client op

let beta_batch_results ?deadline ~on_result client op =
  results_with Anthropic_batch.beta_results ?deadline ~on_result client op
