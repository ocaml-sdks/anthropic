(* stream_check: three short messages, streamed (billed, a few hundred
   tokens of Claude Haiku in all): text, a tool's input, which comes in
   pieces of JSON, and a beta message. Each prints its events as they
   come and the message they build. *)

module A = Anthropic_api

let ( let* ) = Lwt.bind
let client = Anthropic_lwt.Client.from_env ()
let model = "claude-haiku-5-5"

let user text =
  A.Input_message_union.make
    ~role:(User (A.User_input_message.make ~content:(String text) ()))
    ()

let event (e : A.Message_stream_event.t) =
  (match e.type_ with
  | Message_start s -> Printf.printf "  message_start %s\n" s.message.model
  | Content_block_start s -> (
      match s.content_block.type_ with
      | Tool_use t -> Printf.printf "  block %d: tool_use %s\n" s.index t.name
      | Text _ -> Printf.printf "  block %d: text\n" s.index
      | _ -> Printf.printf "  block %d\n" s.index)
  | Content_block_delta { delta = { type_ = Text_delta t }; _ } ->
      Printf.printf "  text %S\n" t.text
  | Content_block_delta { delta = { type_ = Input_json_delta j }; _ } ->
      Printf.printf "  input %S\n" j.partial_json
  | Content_block_delta _ -> print_endline "  another delta"
  | Content_block_stop s -> Printf.printf "  block %d stops\n" s.index
  | Message_delta d ->
      Printf.printf "  message_delta %s, %d output tokens\n"
        (Option.fold ~none:"-" ~some:A.Stop_reason.to_string d.delta.stop_reason)
        d.usage.output_tokens
  | Message_stop -> print_endline "  message_stop"
  | Other _ -> print_endline "  another event");
  Lwt.return_unit

let show (m : A.Message.t) =
  List.iter
    (fun (b : A.Content_block.t) ->
      match b.type_ with
      | Text t -> Printf.printf "  = text %S\n" t.text
      | Tool_use t ->
          Printf.printf "  = tool_use %s %s\n" t.name
            (match Jsont_bytesrw.encode_string Jsont.json t.input with
            | Ok s -> s
            | Error e -> e)
      | _ -> print_endline "  = another block")
    m.content;
  Printf.printf "  = %s, %d input and %d output tokens\n"
    (Option.fold ~none:"-" ~some:A.Stop_reason.to_string m.stop_reason)
    m.usage.input_tokens m.usage.output_tokens

let weather =
  let properties =
    match
      Openapi_runtime.decode_json Jsont.json
        {|{"city": {"type": "string", "description": "A city"}}|}
    with
    | Ok j -> j
    | Error e -> failwith e
  in
  A.Create_message_params_tools_item.Tool
    (A.Tool.make ~name:"get_weather" ~description:"The weather in a city"
       ~input_schema:(A.Input_schema.make ~properties ~required:[ "city" ] ())
       ())

let main =
  print_endline "== text";
  let* m =
    Anthropic_lwt.stream ~on_event:event client
      (A.Messages.create
         ~body:
           (A.Messages.Create_message_params.make ~model ~max_tokens:64
              ~stream:true
              ~messages:[ user "Say hello in five words." ]
              ())
         ())
  in
  show m;
  print_endline "== a tool";
  let* m =
    Anthropic_lwt.stream ~on_event:event client
      (A.Messages.create
         ~body:
           (A.Messages.Create_message_params.make ~model ~max_tokens:128
              ~stream:true ~tools:[ weather ]
              ~tool_choice:
                (A.Tool_choice.make ~type_:(Any (A.Tool_choice_any.make ())) ())
              ~messages:[ user "What is the weather in Paris?" ]
              ())
         ())
  in
  show m;
  print_endline "== beta";
  let* m =
    Anthropic_lwt.beta_stream client
      (A.Beta_messages.create
         ~body:
           (A.Beta_messages.Beta_create_message_params.make ~model
              ~max_tokens:32 ~stream:true
              ~messages:
                [
                  A.Beta_input_message_union.make
                    ~role:
                      (User
                         (A.Beta_user_input_message.make
                            ~content:(String "Say hi.") ()))
                    ();
                ]
              ())
         ())
  in
  Printf.printf "  = %d blocks, %d output tokens\n" (List.length m.content)
    m.usage.output_tokens;
  Lwt.return_unit

let () =
  try Lwt_main.run main
  with Anthropic_lwt.Error e ->
    Format.printf "error: %a@." Openapi_runner.pp_error e;
    exit 1
