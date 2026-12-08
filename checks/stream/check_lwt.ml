(* checks/stream with Anthropic_lwt and libcurl. *)

open Common

let () =
  let client = Anthropic_lwt.Client.from_env () in
  Lwt_main.run
    (Lwt_list.iter_s
       (fun name ->
         let events = ref [] in
         let on_event e =
           events := event e :: !events;
           Lwt.return_unit
         in
         Lwt.catch
           (fun () ->
             Lwt.map
               (fun m -> line name !events (message m))
               (Anthropic_lwt.stream ~retry:Anthropic_lwt.no_retry ~on_event client (op name)))
           (function
             | Anthropic_lwt.Error e -> Lwt.return (line name !events (Format.asprintf "error: %a" Openapi_runner.pp_error e))
             | e -> Lwt.fail e))
       cases)
