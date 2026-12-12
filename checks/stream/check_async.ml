(* checks/stream with Anthropic_async. *)

open Async_kernel
open Common

let main () =
  let client = Anthropic_async.Client.from_env () in
  Deferred.List.iter ~how:`Sequential cases ~f:(fun name ->
      let events = ref [] in
      let on_event e =
        events := event e :: !events;
        return ()
      in
      Monitor.try_with ~extract_exn:true (fun () ->
          Anthropic_async.stream ~on_event
            (Anthropic_async.Client.with_ ~retry:Anthropic_async.no_retry client)
            (op name))
      >>| function
      | Ok m -> line name !events (message m)
      | Error (Anthropic_async.Error e) ->
          line name !events
            (Format.asprintf "error: %a" Openapi_runner.pp_error e)
      | Error e -> raise e)
  >>= fun () ->
  Deferred.List.iter ~how:`Sequential batches ~f:(fun id ->
      let results = ref [] in
      let on_result r =
        results := result r :: !results;
        return ()
      in
      Monitor.try_with ~extract_exn:true (fun () ->
          Anthropic_async.batch_results ~on_result
            (Anthropic_async.Client.with_ ~retry:Anthropic_async.no_retry client)
            (results_op id))
      >>| function
      | Ok () -> line id !results "ended"
      | Error (Anthropic_async.Error e) -> line id !results (error e)
      | Error e -> raise e)

let () = Async_unix.Thread_safe.block_on_async_exn main
