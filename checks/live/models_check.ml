(* models_check: what the Claude API answers without billing anything:
   the models, two at a time (the pages of after_id), one model, the beta
   list, an unknown model's error, the managed agents' sessions (whose
   operations send the beta header they require), and the tokens that a
   message would count. *)

module A = Anthropic_api

let ( let* ) = Lwt.bind
let client = Anthropic_lwt.Client.from_env ()

let step name f =
  Lwt.catch
    (fun () -> Lwt.map (fun s -> Printf.printf "%-26s %s\n%!" name s) (f ()))
    (function
      | Anthropic_lwt.Error e ->
          Lwt.return
            (Format.printf "%-26s error: %a@." name Openapi_runner.pp_error e)
      | e -> Lwt.fail e)

let main =
  let* () =
    step "models, 2 a page" (fun () ->
        let* pages =
          Anthropic_lwt.fold_pages client
            (fun n (_ : A.Model_info.t Openapi_runtime.page) ->
              Lwt.return (n + 1))
            0
            (A.Models.list ~limit:2 ())
        in
        let* all = Anthropic_lwt.all client (A.Models.list ~limit:2 ()) in
        Lwt.return
          (Printf.sprintf "%d models in %d pages: %s" (List.length all) pages
             (String.concat ", "
                (List.map (fun (m : A.Model_info.t) -> m.id) all))))
  in
  let* () =
    step "beta models, first 3" (fun () ->
        let* p = Anthropic_lwt.run client (A.Beta_models.list ~limit:3 ()) in
        Lwt.return
          (String.concat ", "
             (List.map (fun (m : A.Beta_model_info.t) -> m.id) p.items)))
  in
  let* () =
    step "one model" (fun () ->
        let* all = Anthropic_lwt.all client (A.Models.list ()) in
        match all with
        | [] -> Lwt.return "no models?!"
        | m :: _ ->
            let* m =
              Anthropic_lwt.run client (A.Models.get ~model_id:m.id ())
            in
            Lwt.return
              (Printf.sprintf "%s (%s), %s" m.id m.display_name
                 (Option.fold ~none:"no max_tokens"
                    ~some:(Printf.sprintf "max_tokens %d")
                    m.max_tokens)))
  in
  let* () =
    step "an unknown model" (fun () ->
        let* _ =
          Anthropic_lwt.run client (A.Models.get ~model_id:"no-such-model" ())
        in
        Lwt.return "found?!")
  in
  let* () =
    step "sessions (managed agents)" (fun () ->
        let* p = Anthropic_lwt.run client (A.Beta_sessions.list ~limit:2 ()) in
        Lwt.return (Printf.sprintf "%d on the first page" (List.length p.items)))
  in
  step "count_tokens" (fun () ->
      let* all = Anthropic_lwt.all client (A.Models.list ()) in
      let model = match all with m :: _ -> m.id | [] -> "claude-haiku-5-5" in
      let* r =
        Anthropic_lwt.run client
          (A.Messages.count_tokens
             ~body:
               (A.Messages.Count_message_tokens_params.make ~model
                  ~messages:
                    [
                      A.Input_message_union.make
                        ~role:
                          (User
                             (A.User_input_message.make
                                ~content:(String "Hello, Claude") ()))
                        ();
                    ]
                  ())
             ())
      in
      Lwt.return (Printf.sprintf "%d input tokens (%s)" r.input_tokens model))

let () = Lwt_main.run main
