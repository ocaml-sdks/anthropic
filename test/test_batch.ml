(* The results of a message batch, JSON Lines decoded as they come
   (Anthropic_batch): fed in chunks of 7 bytes, which end within lines;
   \r\n line ends and blank lines; a last line without a newline; a whole
   body; a line that is not a result. *)
module A = Anthropic_api
module R = Openapi_runner

let message =
  {|{"id":"msg_1","type":"message","role":"assistant","model":"claude-haiku-5-5","content":[{"type":"text","text":"4","citations":null}],"stop_reason":"end_turn","stop_sequence":null,"usage":{"input_tokens":12,"output_tokens":1}}|}

let body =
  String.concat ""
    [
      {|{"custom_id":"sum","result":{"type":"succeeded","message":|} ^ message
      ^ "}}\n";
      {|{"custom_id":"bad","result":{"type":"errored","error":{"type":"error","error":{"type":"invalid_request_error","message":"max_tokens: Field required"},"request_id":"req_1"}}}|}
      ^ "\r\n";
      "\n";
      {|{"custom_id":"late","result":{"type":"expired"}}|} ^ "\n";
      {|{"custom_id":"stopped","result":{"type":"canceled"}}|};
    ]

let show (r : A.Message_batch_individual_response.t) =
  Printf.printf "  %s: %s\n" r.custom_id
    (match r.result.type_ with
    | Succeeded s ->
        String.concat ""
          (List.filter_map
             (fun (b : A.Content_block.t) ->
               match b.type_ with
               | Text t -> Some ("text " ^ t.text)
               | _ -> None)
             s.message.content)
    | Errored e -> (
        match e.error.error.type_ with
        | Invalid_request_error i -> "invalid_request_error, " ^ i.message
        | _ -> "another error")
    | Canceled -> "canceled"
    | Expired -> "expired"
    | Other _ -> "another result")

let chunks n s =
  List.init
    ((String.length s + n - 1) / n)
    (fun i -> String.sub s (i * n) (min n (String.length s - (i * n))))

let () =
  print_endline "in chunks of 7 bytes:";
  let r = Anthropic_batch.results () in
  List.iter (fun c -> List.iter show (Anthropic_batch.feed r c)) (chunks 7 body);
  List.iter show (Anthropic_batch.finish r);
  print_endline "whole:";
  List.iter show (Anthropic_batch.decode (Anthropic_batch.results ()) body);
  print_endline "not a result:";
  match
    Anthropic_batch.decode
      (Anthropic_batch.results ())
      "{\"custom_id\":\"x\"}\n"
  with
  | _ -> print_endline "  decoded?!"
  | exception R.Error (Unexpected { body; _ }) ->
      Printf.printf "  Unexpected, line %s\n" body
