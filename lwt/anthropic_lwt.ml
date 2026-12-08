include Openapi_lwt.Make (Anthropic_api.Api)

let ( let* ) = Lwt.bind

let event_stream headers =
  List.exists
    (fun (k, v) ->
      String.lowercase_ascii k = "content-type"
      && String.starts_with ~prefix:"text/event-stream" (String.lowercase_ascii (String.trim v)))
    headers

let stream_with make ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials
    ?(on_event = fun _ -> Lwt.return_unit) client op =
  let* d = download ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials client op in
  Lwt.finalize
    (fun () ->
      if event_stream d.headers then (
        let s = make () in
        let* () = Lwt_stream.iter_s (fun chunk -> Lwt_list.iter_s on_event (Anthropic_stream.feed s chunk)) d.body in
        let* () = Lwt_list.iter_s on_event (Anthropic_stream.finish s) in
        Lwt.return (Anthropic_stream.final s))
      else
        (* A message created without stream: the whole message at once. *)
        let b = Buffer.create 4096 in
        let* () = Lwt_stream.iter (Buffer.add_string b) d.body in
        match Openapi_runner.of_http ~headers:d.headers op ~status:d.status (Buffer.contents b) with
        | Ok m -> Lwt.return m
        | Error e -> Lwt.fail (Error e))
    (fun () ->
      d.close ();
      Lwt.return_unit)

let stream ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials ?on_event client op =
  stream_with Anthropic_stream.messages ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry
    ?credentials ?on_event client op

let beta_stream ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials ?on_event client
    op =
  stream_with Anthropic_stream.beta_messages ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry
    ?credentials ?on_event client op

let results_with make ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials ~on_result
    client op =
  let* d = download ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials client op in
  Lwt.finalize
    (fun () ->
      let r = make () in
      let* () = Lwt_stream.iter_s (fun chunk -> Lwt_list.iter_s on_result (Anthropic_batch.feed r chunk)) d.body in
      Lwt_list.iter_s on_result (Anthropic_batch.finish r))
    (fun () ->
      d.close ();
      Lwt.return_unit)

let batch_results ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials ~on_result
    client op =
  results_with Anthropic_batch.results ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry
    ?credentials ~on_result client op

let beta_batch_results ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials
    ~on_result client op =
  results_with Anthropic_batch.beta_results ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry
    ?credentials ~on_result client op
