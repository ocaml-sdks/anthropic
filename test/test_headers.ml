(* The headers of beta operations: the features an operation requires
   first, then those given in ?anthropic_beta, in one comma-separated
   anthropic-beta header. *)
module A = Anthropic_api
module R = Openapi_runner

let show name op =
  let r =
    R.to_http ~base_url:"https://api.anthropic.com" ~auth:(R.Headers []) op
  in
  let betas =
    List.filter_map
      (fun (k, v) -> if k = "anthropic-beta" then Some v else None)
      r.headers
  in
  Printf.printf "%s: %s %s\n  anthropic-beta: %s\n" name r.meth r.url
    (match betas with [] -> "(none)" | l -> String.concat " | " l)

let () =
  show "sessions, required" (A.Beta_sessions.list ());
  show "sessions, and one more"
    (A.Beta_sessions.list ~anthropic_beta:[ "dreaming-2026-04-21" ] ());
  show "models, none required" (A.Beta_models.list ());
  show "models, two given"
    (A.Beta_models.list ~anthropic_beta:[ "a-2026"; "b-2026" ] ())
