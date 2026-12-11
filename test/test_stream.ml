(* Streams as the API sends them, fed in pieces of 7 bytes (so that
   events and lines are cut anywhere), and the messages they build. *)

module R = Openapi_runner
module S = Anthropic_stream
module A = Anthropic_api

let sse events =
  String.concat ""
    (List.map
       (fun (name, data) -> Printf.sprintf "event: %s\ndata: %s\n\n" name data)
       events)

let chunks n s =
  let rec go i acc =
    if i >= String.length s then List.rev acc
    else go (i + n) (String.sub s i (min n (String.length s - i)) :: acc)
  in
  go 0 []

let json codec v =
  match Jsont_bytesrw.encode_string codec v with Ok s -> s | Error e -> e

let start ?(model = "claude-opus-5-5") () =
  ( "message_start",
    Printf.sprintf
      {|{"type":"message_start","message":{"id":"msg_01","type":"message","role":"assistant","model":%S,"content":[],"stop_reason":null,"stop_sequence":null,"usage":{"input_tokens":25,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":1,"service_tier":"standard"}}}|}
      model )

let stop_with reason output =
  [
    ( "message_delta",
      Printf.sprintf
        {|{"type":"message_delta","delta":{"stop_reason":%S,"stop_sequence":null},"usage":{"output_tokens":%d,"input_tokens":null}}|}
        reason output );
    ("message_stop", {|{"type":"message_stop"}|});
  ]

let block_start i block =
  ( "content_block_start",
    Printf.sprintf
      {|{"type":"content_block_start","index":%d,"content_block":%s}|} i block
  )

let block_delta i delta =
  ( "content_block_delta",
    Printf.sprintf {|{"type":"content_block_delta","index":%d,"delta":%s}|} i
      delta )

let block_stop i =
  ( "content_block_stop",
    Printf.sprintf {|{"type":"content_block_stop","index":%d}|} i )

let event_name (e : A.Message_stream_event.t) =
  match e.type_ with
  | Message_start _ -> "message_start"
  | Message_delta _ -> "message_delta"
  | Message_stop -> "message_stop"
  | Content_block_start _ -> "content_block_start"
  | Content_block_delta _ -> "content_block_delta"
  | Content_block_stop _ -> "content_block_stop"
  | Other _ -> "other"

let run name events =
  Printf.printf "== %s\n" name;
  let s = S.messages () in
  match List.concat_map (S.feed s) (chunks 7 (sse events)) @ S.finish s with
  | evs -> (
      Printf.printf "  events: %s\n"
        (String.concat " " (List.map event_name evs));
      Printf.printf "  stopped: %b\n" (S.stopped s);
      match S.message s with
      | m -> Printf.printf "  message: %s\n" (json A.Message.jsont m)
      | exception R.Error e -> Format.printf "  message: %a@." R.pp_error e)
  | exception R.Error e ->
      Format.printf "  error: %a@." R.pp_error e;
      Printf.printf "  stopped: %b\n" (S.stopped s)

let () =
  run "text, two pieces, a ping"
    ([
       start ();
       block_start 0 {|{"type":"text","text":""}|};
       ("ping", {|{"type": "ping"}|});
       block_delta 0 {|{"type":"text_delta","text":"Hello"}|};
       block_delta 0 {|{"type":"text_delta","text":", world"}|};
       block_stop 0;
     ]
    @ stop_with "end_turn" 15);
  run "a tool, its input in pieces; a tool without input"
    ([
       start ();
       block_start 0 {|{"type":"text","text":"Let me check."}|};
       block_stop 0;
       block_start 1
         {|{"type":"tool_use","id":"toolu_01","name":"get_weather","input":{},"caller":{"type":"direct"}}|};
       block_delta 1 {|{"type":"input_json_delta","partial_json":""}|};
       block_delta 1
         {|{"type":"input_json_delta","partial_json":"{\"location\": \"San Fra"}|};
       block_delta 1
         {|{"type":"input_json_delta","partial_json":"ncisco, CA\", \"unit\": \"celsius\"}"}|};
       block_stop 1;
       block_start 2
         {|{"type":"tool_use","id":"toolu_02","name":"get_time","input":{},"caller":{"type":"direct"}}|};
       block_stop 2;
     ]
    @ stop_with "tool_use" 89);
  run "thinking, then its signature; citations"
    ([
       start ();
       block_start 0 {|{"type":"thinking","thinking":"","signature":""}|};
       block_delta 0 {|{"type":"thinking_delta","thinking":"Two plus two"}|};
       block_delta 0 {|{"type":"thinking_delta","thinking":" is four."}|};
       block_delta 0 {|{"type":"signature_delta","signature":"EqQBCgIYAhIM"}|};
       block_stop 0;
       block_start 1 {|{"type":"text","text":"","citations":null}|};
       block_delta 1 {|{"type":"text_delta","text":"The sky is blue."}|};
       block_delta 1
         {|{"type":"citations_delta","citation":{"type":"char_location","cited_text":"The sky is blue.","document_index":0,"document_title":"Notes","start_char_index":0,"end_char_index":16}}|};
       block_stop 1;
     ]
    @ stop_with "end_turn" 40);
  run "the usage's totals: those sent replace the message's"
    [
      start ();
      ( "message_delta",
        {|{"type":"message_delta","delta":{"stop_reason":"max_tokens","stop_sequence":null},"usage":{"output_tokens":64,"input_tokens":30,"cache_read_input_tokens":12,"server_tool_use":{"web_search_requests":1}}}|}
      );
      ("message_stop", {|{"type":"message_stop"}|});
    ];
  run "an event of a kind to come, and a delta of a kind to come"
    ([
       start ();
       ("future_event", {|{"type":"future_event","anything":[1,2]}|});
       block_start 0 {|{"type":"text","text":"a"}|};
       block_delta 0 {|{"type":"future_delta","x":1}|};
       block_stop 0;
     ]
    @ stop_with "end_turn" 2);
  run "an error in the stream"
    [
      start ();
      block_start 0 {|{"type":"text","text":""}|};
      block_delta 0 {|{"type":"text_delta","text":"Hel"}|};
      ( "error",
        {|{"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}|}
      );
    ];
  run "a tool's input that is not JSON"
    [
      start ();
      block_start 0
        {|{"type":"tool_use","id":"toolu_01","name":"f","input":{},"caller":{"type":"direct"}}|};
      block_delta 0 {|{"type":"input_json_delta","partial_json":"{\"a\": "}|};
      block_stop 0;
    ];
  run "an event before message_start"
    [ block_start 0 {|{"type":"text","text":""}|} ];
  run "data that is not JSON" [ start (); ("content_block_delta", "{oops") ];
  (* The message so far, while it streams. *)
  print_endline "== the message so far";
  let s = S.messages () in
  List.iter
    (fun e -> ignore (S.feed s (sse [ e ])))
    [
      start ();
      block_start 0 {|{"type":"text","text":""}|};
      block_delta 0 {|{"type":"text_delta","text":"Hal"}|};
    ];
  (match (S.message s).content with
  | [ { type_ = Text t } ] ->
      Printf.printf "  text so far: %S, stopped: %b\n" t.text (S.stopped s)
  | _ -> print_endline "  unexpected content");
  (* The last event without its blank line. *)
  print_endline "== no blank line at the end";
  let s = S.messages () in
  let body = sse ([ start () ] @ stop_with "end_turn" 1) in
  let body = String.sub body 0 (String.length body - 2) in
  let evs = S.feed s body in
  let last = S.finish s in
  Printf.printf "  %d events, then %d; stopped: %b\n" (List.length evs)
    (List.length last) (S.stopped s);
  (* Beta: a compaction block, whose delta is its final value; a fallback
     block, which names the model that answers. *)
  print_endline "== beta: compaction, fallback";
  let s = S.beta_messages () in
  let evs =
    List.concat_map (S.feed s)
      (chunks 7
         (sse
            ([
               start ~model:"claude-opus-5" ();
               block_start 0
                 {|{"type":"fallback","from":{"model":"claude-opus-5"},"to":{"model":"claude-sonnet-5-5"},"trigger":{"type":"refusal","category":null}}|};
               block_stop 0;
               block_start 1 {|{"type":"compaction","content":null}|};
               block_delta 1
                 {|{"type":"compaction_delta","content":"Summary of the conversation.","encrypted_content":null}|};
               block_stop 1;
             ]
            @ stop_with "end_turn" 3)))
  in
  Printf.printf "  %d events\n" (List.length evs);
  Printf.printf "  message: %s\n" (json A.Beta_message.jsont (S.message s))
