module R = Openapi_runner

type 'a t = { jsont : 'a Jsont.t; pending : Buffer.t }

let make jsont = { jsont; pending = Buffer.create 4096 }
let results () = make Anthropic_api.Message_batch_individual_response.jsont

let beta_results () =
  make Anthropic_api.Beta_message_batch_individual_response.jsont

let body s =
  if String.length s <= R.max_error_body then s
  else String.sub s 0 R.max_error_body

(* A line, without its \r if it ends with \r\n; blank lines are skipped. *)
let line r l =
  let l =
    if String.ends_with ~suffix:"\r" l then String.sub l 0 (String.length l - 1)
    else l
  in
  if String.trim l = "" then None
  else
    match Openapi_runtime.decode_json r.jsont l with
    | Ok v -> Some v
    | Error reason ->
        raise
          (R.Error
             (R.Unexpected
                {
                  status = 200;
                  reason = "a batch result: " ^ reason;
                  body = body l;
                }))

let feed r chunk =
  match String.rindex_opt chunk '\n' with
  | None ->
      Buffer.add_string r.pending chunk;
      []
  | Some i ->
      Buffer.add_substring r.pending chunk 0 i;
      let complete = Buffer.contents r.pending in
      Buffer.clear r.pending;
      Buffer.add_substring r.pending chunk (i + 1) (String.length chunk - i - 1);
      List.filter_map (line r) (String.split_on_char '\n' complete)

let finish r =
  let rest = Buffer.contents r.pending in
  Buffer.clear r.pending;
  Option.to_list (line r rest)

let decode r body =
  let l = feed r body in
  l @ finish r

let decoder r =
  { R.Stream.feed = feed r; finish = (fun () -> finish r); result = ignore }
