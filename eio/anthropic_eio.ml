include Openapi_eio.Make (Anthropic_api.Api)

let event_stream headers =
  List.exists
    (fun (k, v) ->
      String.lowercase_ascii k = "content-type"
      && String.starts_with ~prefix:"text/event-stream" (String.lowercase_ascii (String.trim v)))
    headers

let stream_with make ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials
    ?(on_event = ignore) client op =
  download ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials client op (fun d ->
      if event_stream d.headers then (
        let s = make () in
        let buf = Cstruct.create 65536 in
        let rec loop () =
          match Eio.Flow.single_read d.body buf with
          | n ->
              List.iter on_event (Anthropic_stream.feed s (Cstruct.to_string ~len:n buf));
              loop ()
          | exception End_of_file -> ()
        in
        loop ();
        List.iter on_event (Anthropic_stream.finish s);
        Anthropic_stream.final s)
      else
        (* A message created without stream: the whole message at once. *)
        match Openapi_runner.of_http ~headers:d.headers op ~status:d.status (Eio.Flow.read_all d.body) with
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
  download ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials client op (fun d ->
      let r = make () in
      let buf = Cstruct.create 65536 in
      let rec loop () =
        match Eio.Flow.single_read d.body buf with
        | n ->
            List.iter on_result (Anthropic_batch.feed r (Cstruct.to_string ~len:n buf));
            loop ()
        | exception End_of_file -> ()
      in
      loop ();
      List.iter on_result (Anthropic_batch.finish r))

let batch_results ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials ~on_result
    client op =
  results_with Anthropic_batch.results ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry
    ?credentials ~on_result client op

let beta_batch_results ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry ?credentials
    ~on_result client op =
  results_with Anthropic_batch.beta_results ?timeout ?retry ?idempotent ?follow_redirects ?headers ?on_response ?on_retry
    ?credentials ~on_result client op
