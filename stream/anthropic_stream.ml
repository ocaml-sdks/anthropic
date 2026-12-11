(* The message is rebuilt as JSON, as the events give it, and decoded
   once asked for: the content blocks of the events' start are of other
   types than the message's, and a JSON value follows any member that the
   specification adds. The rules are those of Anthropic's TypeScript
   SDK (MessageStream's accumulateMessage). *)

module R = Openapi_runner
module Sse = Openapi_runtime.Sse

type json = Jsont.json

let meta = Jsont.Meta.none

let mem k = function
  | Jsont.Object (ms, _) ->
      List.find_map (fun ((n, _), v) -> if n = k then Some v else None) ms
  | _ -> None

(* [set k v o] is the object [o] with the member [k] set to [v]. *)
let set k v = function
  | Jsont.Object (ms, m) ->
      if List.exists (fun ((n, _), _) -> n = k) ms then
        Jsont.Object
          ( List.map
              (fun (((n, _) as name), old) -> (name, if n = k then v else old))
              ms,
            m )
      else Jsont.Object (ms @ [ ((k, meta), v) ], m)
  | j -> j

let str k j =
  match mem k j with Some (Jsont.String (s, _)) -> Some s | _ -> None

let present k j =
  match mem k j with None | Some (Jsont.Null _) -> None | Some v -> Some v

let string s = Jsont.String (s, meta)

(* The first 64 KiB of a body, as the runners' errors keep. *)
let body s =
  if String.length s <= R.max_error_body then s
  else String.sub s 0 R.max_error_body

let unexpected ~reason data =
  R.Error (R.Unexpected { status = 200; reason; body = body data })

(* An error event: {"type": "error", "error": {"type": T, "message": M}}. *)
let stream_error data j =
  let e = Option.value (mem "error" j) ~default:j in
  R.Error
    (R.Status
       {
         status = 200;
         kind = str "type" e;
         message = Option.value (str "message" e) ~default:"error event";
         code = None;
         param = None;
         details = [];
         body = body data;
       })

type ('event, 'message) t = {
  event_jsont : 'event Jsont.t;
  message_jsont : 'message Jsont.t;
  parser : Sse.parser;
  mutable message : json option; (* message_start's, its content aside *)
  blocks : (int, json) Hashtbl.t; (* the content blocks, by index *)
  inputs : (int, Buffer.t) Hashtbl.t; (* the pieces of tools' input *)
  mutable stopped : bool;
}

let make event_jsont message_jsont =
  {
    event_jsont;
    message_jsont;
    parser = Sse.parser ();
    message = None;
    blocks = Hashtbl.create 8;
    inputs = Hashtbl.create 2;
    stopped = false;
  }

let messages () =
  make Anthropic_api.Message_stream_event.jsont Anthropic_api.Message.jsont

let beta_messages () =
  make Anthropic_api.Beta_message_stream_event.jsont
    Anthropic_api.Beta_message.jsont

let stopped s = s.stopped

(* The blocks whose input comes in pieces. *)
let tool_input block =
  match str "type" block with
  | Some ("tool_use" | "server_tool_use" | "mcp_tool_use") -> true
  | _ -> false

let index j =
  match mem "index" j with
  | Some (Jsont.Number (f, _)) -> Some (int_of_float f)
  | _ -> None

(* A delta, to the block it extends. Deltas for another kind of block, or
   of an unknown kind, change nothing. *)
let delta s i block d =
  let append k piece =
    let before = Option.value (str k block) ~default:"" in
    Hashtbl.replace s.blocks i (set k (string (before ^ piece)) block)
  in
  match (str "type" d, str "type" block) with
  | Some "text_delta", Some "text" -> Option.iter (append "text") (str "text" d)
  | Some "thinking_delta", Some "thinking" ->
      Option.iter (append "thinking") (str "thinking" d)
  | Some "signature_delta", Some "thinking" ->
      Option.iter
        (fun sg ->
          Hashtbl.replace s.blocks i (set "signature" (string sg) block))
        (str "signature" d)
  | Some "citations_delta", Some "text" ->
      let before =
        match mem "citations" block with
        | Some (Jsont.Array (l, _)) -> l
        | _ -> []
      in
      Option.iter
        (fun c ->
          Hashtbl.replace s.blocks i
            (set "citations" (Jsont.Array (before @ [ c ], meta)) block))
        (mem "citation" d)
  | Some "input_json_delta", _ when tool_input block ->
      let b =
        match Hashtbl.find_opt s.inputs i with
        | Some b -> b
        | None ->
            let b = Buffer.create 64 in
            Hashtbl.replace s.inputs i b;
            b
      in
      Option.iter (Buffer.add_string b) (str "partial_json" d)
  | Some "compaction_delta", Some "compaction" ->
      (* The block's final value, content null for a failed compaction. *)
      let block =
        set "content"
          (Option.value (mem "content" d) ~default:(Jsont.Null ((), meta)))
          block
      in
      let block =
        match mem "encrypted_content" d with
        | Some v -> set "encrypted_content" v block
        | None -> block
      in
      Hashtbl.replace s.blocks i block
  | _ -> ()

(* A tool's input, once its block ends: the pieces, or the block's own
   input (usually {}) when none came. *)
let end_block s data i =
  match (Hashtbl.find_opt s.blocks i, Hashtbl.find_opt s.inputs i) with
  | Some block, Some b -> (
      Hashtbl.remove s.inputs i;
      let text = Buffer.contents b in
      if String.trim text <> "" then
        match Openapi_runtime.decode_json Jsont.json text with
        | Ok input -> Hashtbl.replace s.blocks i (set "input" input block)
        | Error reason ->
            raise
              (unexpected
                 ~reason:("the input of a tool is not JSON: " ^ reason)
                 data))
  | _ -> ()

(* message_delta: the stop reason and its details, the container, the
   final usage, and the members of the event that the message has too
   (context_management, input_transformations). The usage's counters are
   totals: each one sent replaces the message's. *)
let message_delta s j m =
  let m =
    match mem "delta" j with
    | Some d ->
        let m =
          List.fold_left
            (fun m k ->
              set k (Option.value (mem k d) ~default:(Jsont.Null ((), meta))) m)
            m
            [ "stop_reason"; "stop_sequence"; "stop_details" ]
        in
        Option.fold ~none:m
          ~some:(fun c -> set "container" c m)
          (present "container" d)
    | None -> m
  in
  let m =
    match (mem "usage" j, mem "usage" m) with
    | Some (Jsont.Object (us, _)), Some usage ->
        let usage =
          List.fold_left
            (fun usage ((k, _), v) ->
              match v with Jsont.Null _ -> usage | v -> set k v usage)
            usage us
        in
        set "usage" usage m
    | _ -> m
  in
  let m =
    match j with
    | Jsont.Object (ms, _) ->
        List.fold_left
          (fun m ((k, _), v) ->
            match (k, v) with
            | ("type" | "delta" | "usage"), _ | _, Jsont.Null _ -> m
            | k, v -> set k v m)
          m ms
    | _ -> m
  in
  s.message <- Some m

let apply s data j =
  match (str "type" j, s.message) with
  | Some "error", _ -> raise (stream_error data j)
  | Some "message_start", _ -> (
      match mem "message" j with
      | Some m ->
          s.message <- Some m;
          Hashtbl.reset s.blocks;
          Hashtbl.reset s.inputs;
          (match mem "content" m with
          | Some (Jsont.Array (l, _)) ->
              List.iteri (fun i b -> Hashtbl.replace s.blocks i b) l
          | _ -> ());
          s.stopped <- false
      | None ->
          raise (unexpected ~reason:"message_start without a message" data))
  | Some _, None ->
      raise (unexpected ~reason:"an event before message_start" data)
  | Some "content_block_start", Some m -> (
      match (index j, mem "content_block" j) with
      | Some i, Some block ->
          Hashtbl.replace s.blocks i block;
          (* A fallback block names the model that answers. *)
          if str "type" block = Some "fallback" then
            Option.iter
              (fun model -> s.message <- Some (set "model" (string model) m))
              (Option.bind (mem "to" block) (str "model"))
      | _ ->
          raise
            (unexpected
               ~reason:"content_block_start without an index or a block" data))
  | Some "content_block_delta", Some _ -> (
      match (index j, mem "delta" j) with
      | Some i, Some d ->
          Option.iter
            (fun block -> delta s i block d)
            (Hashtbl.find_opt s.blocks i)
      | _ ->
          raise
            (unexpected
               ~reason:"content_block_delta without an index or a delta" data))
  | Some "content_block_stop", Some _ ->
      Option.iter (end_block s data) (index j)
  | Some "message_delta", Some m -> message_delta s j m
  | Some "message_stop", Some _ -> s.stopped <- true
  | _ -> ()

let add s (e : Sse.event) =
  if e.event = Some "ping" then None
  else
    let j =
      match Openapi_runtime.decode_json Jsont.json e.data with
      | Ok j -> j
      | Error reason -> raise (unexpected ~reason e.data)
    in
    if e.event = Some "error" then raise (stream_error e.data j);
    if str "type" j = Some "ping" then None
    else (
      apply s e.data j;
      match Openapi_runtime.decode_json s.event_jsont e.data with
      | Ok ev -> Some ev
      | Error reason -> raise (unexpected ~reason e.data))

let feed s chunk = List.filter_map (add s) (Sse.feed s.parser chunk)
let finish s = List.filter_map (add s) (Sse.finish s.parser)

let rec final s =
  if s.stopped then message s
  else raise (unexpected ~reason:"the stream ended before message_stop" "")

and message s =
  match s.message with
  | None -> raise (unexpected ~reason:"no message_start yet" "")
  | Some m -> (
      let n = Hashtbl.fold (fun i _ n -> max n (i + 1)) s.blocks 0 in
      let content =
        List.filter_map (Hashtbl.find_opt s.blocks) (List.init n Fun.id)
      in
      let m = set "content" (Jsont.Array (content, meta)) m in
      let text =
        match Jsont_bytesrw.encode_string Jsont.json m with
        | Ok t -> t
        | Error e -> failwith e
      in
      match Openapi_runtime.decode_json s.message_jsont text with
      | Ok v -> v
      | Error reason -> raise (unexpected ~reason text))

let decoder s =
  {
    Openapi_runner.Stream.feed = feed s;
    finish = (fun () -> finish s);
    result = (fun () -> final s);
  }
