(* anthropic-gen SPEC OUTDIR: the library anthropic_api, Anthropic's API,
   from its OpenAPI specification (gen/spec/anthropic.json). *)

open Openapi_gen

let profile =
  {
    Profile.default with
    api = "the Claude API";
    spec = "Anthropic's OpenAPI specification";
    generator = "anthropic-gen";
    env = Some "ANTHROPIC";
    (* The key goes in x-api-key. *)
    credentials = Some [ ("ANTHROPIC_API_KEY", Header "x-api-key") ];
    (* Every request names the API version, which has not changed since
       2023: new features come with anthropic-beta headers instead. *)
    client_headers = [ ("anthropic-version", "2023-06-01") ];
    (* The beta features an operation requires
       (x-anthropic-beta-required), sent before those the caller gives in
       ?anthropic_beta, as Anthropic's SDKs do. *)
    operation_headers =
      (fun o ->
        match Profile.member "x-anthropic-beta-required" o.operation with
        | Some (`List (_ :: _ as l)) ->
            [
              ( "anthropic-beta",
                String.concat ","
                  (List.filter_map
                     (function `String f -> Some f | _ -> None)
                     l) );
            ]
        | _ -> []);
    (* The events of streamed messages (stream: true) and the lines of a
       batch's results, which the specification describes but no
       operation returns. *)
    extra_schemas =
      (function
      | "messages" -> [ "MessageStreamEvent"; "MessageBatchIndividualResponse" ]
      | "beta_messages" ->
          [ "BetaMessageStreamEvent"; "BetaMessageBatchIndividualResponse" ]
      | _ -> []);
    (* As Anthropic's own SDKs: 409 retried, and every method. *)
    retry_rules =
      Some
        "{ Retry.default_rules with classify = Retry.classify ~conflict:true; \
         retry_all_methods = true }";
    (* A message that is not streamed may take minutes: Anthropic's own
       SDKs wait 10. *)
    timeout = Some 600.;
  }

let rec mkdir_p d =
  if not (Sys.file_exists d) then (
    mkdir_p (Filename.dirname d);
    Sys.mkdir d 0o755)

let () =
  match Sys.argv with
  | [| _; spec; outdir |] ->
      let spec = Library.prepare (Yojson.Safe.from_file spec) in
      let r =
        Library.generate ~public_name:"anthropic-api" ~profile ~spec
          ~library:"anthropic_api" ()
      in
      mkdir_p outdir;
      List.iter
        (fun (f, s) ->
          Out_channel.with_open_bin (Filename.concat outdir f) (fun oc ->
              output_string oc s))
        r.files;
      List.iter
        (fun (f, (s : Normalise.skipped)) ->
          Printf.printf "  skipped %s.%s (%s %s): %s\n" f s.sk_fn s.sk_meth
            s.sk_path s.reason)
        r.skipped;
      Printf.printf
        "%d groups, %d operations (%d skipped), %d schemas in %d units\n"
        r.groups r.operations (List.length r.skipped) r.schemas r.units;
      if r.skipped <> [] then exit 1
  | _ ->
      prerr_endline "usage: anthropic-gen SPEC OUTDIR";
      exit 2
