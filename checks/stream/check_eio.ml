(* checks/stream with Anthropic_eio. *)

open Common

let () =
  Eio_main.run @@ fun env ->
  Eio.Switch.run @@ fun sw ->
  let conn =
    Openapi_eio.make ~sw ~net:(Eio.Stdenv.net env) ~clock:(Eio.Stdenv.clock env)
      ()
  in
  let client = Anthropic_eio.Client.from_env conn in
  List.iter
    (fun name ->
      let events = ref [] in
      let on_event e = events := event e :: !events in
      match
        Anthropic_eio.stream ~on_event
          (Anthropic_eio.Client.with_ ~retry:Anthropic_eio.no_retry client)
          (op name)
      with
      | m -> line name !events (message m)
      | exception Anthropic_eio.Error e ->
          line name !events
            (Format.asprintf "error: %a" Openapi_runner.pp_error e))
    cases;
  List.iter
    (fun id ->
      let results = ref [] in
      let on_result r = results := result r :: !results in
      match
        Anthropic_eio.batch_results ~on_result
          (Anthropic_eio.Client.with_ ~retry:Anthropic_eio.no_retry client)
          (results_op id)
      with
      | () -> line id !results "ended"
      | exception Anthropic_eio.Error e -> line id !results (error e))
    batches
