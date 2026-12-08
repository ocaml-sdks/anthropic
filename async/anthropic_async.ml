open Async_kernel

include Openapi_async.Make (Anthropic_api.Api)

let event_stream headers =
  List.exists
    (fun (k, v) ->
      String.lowercase_ascii k = "content-type"
      && String.starts_with ~prefix:"text/event-stream" (String.lowercase_ascii (String.trim v)))
    headers

(* Ends with the transfer's error, if it broke off. *)
let transferred (d : download) = d.transfer >>| function Ok () -> () | Error e -> raise (Error e)

let stream_with make ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials
    ?(on_event = fun _ -> return ()) client op =
  download ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials client op
  >>= fun d ->
  Monitor.protect
    ~finally:(fun () ->
      Pipe.close_read d.body;
      return ())
    (fun () ->
      if event_stream d.headers then
        let s = make () in
        let events l = Deferred.List.iter ~how:`Sequential l ~f:on_event in
        Pipe.iter d.body ~f:(fun chunk -> events (Anthropic_stream.feed s chunk)) >>= fun () ->
        transferred d >>= fun () ->
        events (Anthropic_stream.finish s) >>| fun () -> Anthropic_stream.final s
      else
        (* A message created without stream: the whole message at once. *)
        Pipe.to_list d.body >>= fun chunks ->
        transferred d >>| fun () ->
        match Openapi_runner.of_http ~headers:d.headers op ~status:d.status (String.concat "" chunks) with
        | Ok m -> m
        | Error e -> raise (Error e))

let stream ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials ?on_event client op =
  stream_with Anthropic_stream.messages ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry
    ?credentials ?on_event client op

let beta_stream ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials ?on_event client
    op =
  stream_with Anthropic_stream.beta_messages ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry
    ?credentials ?on_event client op

let results_with make ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials ~on_result
    client op =
  download ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials client op
  >>= fun d ->
  Monitor.protect
    ~finally:(fun () ->
      Pipe.close_read d.body;
      return ())
    (fun () ->
      let r = make () in
      let results l = Deferred.List.iter ~how:`Sequential l ~f:on_result in
      Pipe.iter d.body ~f:(fun chunk -> results (Anthropic_batch.feed r chunk)) >>= fun () ->
      transferred d >>= fun () -> results (Anthropic_batch.finish r))

let batch_results ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials ~on_result
    client op =
  results_with Anthropic_batch.results ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry
    ?credentials ~on_result client op

let beta_batch_results ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials
    ~on_result client op =
  results_with Anthropic_batch.beta_results ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry
    ?credentials ~on_result client op
