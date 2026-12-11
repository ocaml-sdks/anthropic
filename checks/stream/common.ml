(* The cases of checks/stream, the same for each runner: the request, and
   how to print what comes back. *)

module A = Anthropic_api

let cases = [ "stream"; "error"; "cut"; "whole"; "overloaded" ]

let op model =
  A.Messages.create
    ~body:
      (A.Messages.Create_message_params.make ~model ~max_tokens:16
         ~stream:(model <> "whole")
         ~messages:
           [
             A.Input_message_union.make
               ~role:
                 (User (A.User_input_message.make ~content:(String "Hi") ()))
               ();
           ]
         ())
    ()

let event (e : A.Message_stream_event.t) =
  match e.type_ with
  | Message_start _ -> "start"
  | Content_block_start _ -> "block"
  | Content_block_delta { delta = { type_ = Text_delta t }; _ } ->
      Printf.sprintf "%S" t.text
  | Content_block_delta _ -> "delta"
  | Content_block_stop _ -> "stop"
  | Message_delta _ -> "message_delta"
  | Message_stop -> "message_stop"
  | Other _ -> "other"

let message (m : A.Message.t) =
  let text =
    String.concat ""
      (List.map
         (function { A.Content_block.type_ = Text t } -> t.text | _ -> "?")
         m.content)
  in
  Printf.sprintf "%S, %s, %d output tokens" text
    (Option.fold ~none:"no stop reason" ~some:A.Stop_reason.to_string
       m.stop_reason)
    m.usage.output_tokens

(* Message batches' results (batch_results). *)
let batches = [ "msgbatch_ok"; "msgbatch_bad"; "msgbatch_missing" ]
let results_op id = A.Messages.batches_results ~message_batch_id:id ()

let result (r : A.Message_batch_individual_response.t) =
  r.custom_id ^ ":"
  ^
  match r.result.type_ with
  | Succeeded _ -> "succeeded"
  | Errored _ -> "errored"
  | Canceled -> "canceled"
  | Expired -> "expired"
  | Other _ -> "other"

(* An error, without the decoder's own words after the reason's first
   colon. *)
let error (e : Openapi_runner.error) =
  match e with
  | Unexpected { status; reason; _ } ->
      Printf.sprintf "error: HTTP %d, unexpected response: %s" status
        (match String.index_opt reason ':' with
        | Some i -> String.sub reason 0 i
        | None -> reason)
  | e -> Format.asprintf "error: %a" Openapi_runner.pp_error e

let line name events outcome =
  Printf.printf "%-10s [%s] %s\n%!" name
    (String.concat " " (List.rev events))
    outcome
