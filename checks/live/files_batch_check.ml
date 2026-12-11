(* files_batch_check [BATCH_ID]: the Files API and message batches, live.
   It uploads a small text file, reads its metadata, finds it in the
   list, tries to download it (the API lets you download only the files
   that tools create) and deletes it. Then it creates a batch of two
   short messages to Claude Haiku (billed, at half the price of
   messages), waits for it to end, reads its results as they stream in
   (Anthropic_lwt.batch_results) and whole (run, then
   Anthropic_batch.decode), and deletes the batch. A batch may take up to
   24 hours: after 30 minutes the check stops and prints its ID, which a
   second run takes to resume. *)

module A = Anthropic_api

let ( let* ) = Lwt.bind
let client = Anthropic_lwt.Client.from_env ()
let model = "claude-haiku-5-5"

let attempt name f =
  Lwt.catch f (function
    | Anthropic_lwt.Error e ->
        Lwt.return
          (Format.printf "  %s: error: %a@." name Openapi_runner.pp_error e)
    | e -> Lwt.fail e)

let files () =
  print_endline "== files";
  let data = "Hello from OCaml.\n" in
  let* f =
    Anthropic_lwt.run client
      (A.Files.upload
         ~body:
           (A.Files.Upload_body.make
              ~file:
                (Openapi_runtime.Multipart.file ~filename:"hello.txt"
                   ~content_type:"text/plain" data)
              ())
         ())
  in
  Printf.printf "  uploaded: %s, %d bytes, %s\n" f.filename f.size_bytes
    f.mime_type;
  Lwt.finalize
    (fun () ->
      let* m =
        Anthropic_lwt.run client (A.Files.get_metadata ~file_id:f.id ())
      in
      Printf.printf "  metadata: %s, %d bytes\n" m.filename m.size_bytes;
      let* all = Anthropic_lwt.all client (A.Files.list ()) in
      Printf.printf "  listed: %b\n"
        (List.exists (fun (g : A.File_metadata_schema.t) -> g.id = f.id) all);
      attempt "download" (fun () ->
          let* d =
            Anthropic_lwt.run client (A.Files.download ~file_id:f.id ())
          in
          Printf.printf "  download: %b\n" (d = data);
          Lwt.return_unit))
    (fun () ->
      attempt "delete" (fun () ->
          let* _ = Anthropic_lwt.run client (A.Files.delete ~file_id:f.id ()) in
          print_endline "  deleted";
          Lwt.return_unit))

let question text =
  A.Input_message_union.make
    ~role:(User (A.User_input_message.make ~content:(String text) ()))
    ()

let request custom_id text =
  A.Message_batch_individual_request_params.make ~custom_id
    ~params:
      (A.Messages.Create_message_params.make ~model ~max_tokens:16
         ~messages:[ question text ]
         ())
    ()

let show (r : A.Message_batch_individual_response.t) =
  Printf.printf "    %s: %s\n" r.custom_id
    (match r.result.type_ with
    | Succeeded s ->
        String.concat ""
          (List.filter_map
             (fun (b : A.Content_block.t) ->
               match b.type_ with
               | Text t -> Some (String.trim t.text)
               | _ -> None)
             s.message.content)
    | Errored _ -> "errored"
    | Canceled -> "canceled"
    | Expired -> "expired"
    | Other _ -> "another result")

let rec wait id deadline =
  let* b =
    Anthropic_lwt.run client
      (A.Messages.batches_retrieve ~message_batch_id:id ())
  in
  match b.processing_status with
  | Ended -> Lwt.return (Some b)
  | _ when Unix.gettimeofday () > deadline -> Lwt.return None
  | _ ->
      let* () = Lwt_unix.sleep 15. in
      wait id deadline

let batch resume =
  print_endline "== batch";
  let* id =
    match resume with
    | Some id ->
        Printf.printf "  resumed: %s\n" id;
        Lwt.return id
    | None ->
        let* b =
          Anthropic_lwt.run client
            (A.Messages.batches_create
               ~body:
                 (A.Messages.Create_message_batch_params.make
                    ~requests:
                      [
                        request "sum"
                          "What is 2 + 2? Answer with the number only.";
                        request "capital"
                          "What is the capital of France? Answer with one word.";
                      ]
                    ())
               ())
        in
        Printf.printf "  created: %s, %d processing\n%!" b.id
          b.request_counts.processing;
        Lwt.return b.id
  in
  let* ended = wait id (Unix.gettimeofday () +. 1800.) in
  match ended with
  | None ->
      Printf.printf
        "  not ended after 30 minutes: run files_batch_check %s later\n" id;
      Lwt.return_unit
  | Some b ->
      Printf.printf "  ended: %d succeeded, %d errored\n"
        b.request_counts.succeeded b.request_counts.errored;
      print_endline "  results, as they stream in:";
      let* () =
        Anthropic_lwt.batch_results client
          (A.Messages.batches_results ~message_batch_id:id ())
          ~on_result:(fun r ->
            show r;
            Lwt.return_unit)
      in
      let* whole =
        Anthropic_lwt.run client
          (A.Messages.batches_results ~message_batch_id:id ())
      in
      Printf.printf "  results, whole: %d\n"
        (List.length
           (Anthropic_batch.decode (Anthropic_batch.results ()) whole));
      attempt "delete" (fun () ->
          let* _ =
            Anthropic_lwt.run client
              (A.Messages.batches_delete ~message_batch_id:id ())
          in
          print_endline "  deleted";
          Lwt.return_unit)

let () =
  let resume = if Array.length Sys.argv > 1 then Some Sys.argv.(1) else None in
  Lwt_main.run
    (let* () = if resume = None then files () else Lwt.return_unit in
     batch resume)
