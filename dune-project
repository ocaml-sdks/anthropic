(lang dune 3.18)
(name anthropic-api)
(generate_opam_files true)
(license ISC)
(authors "Jérôme Vouillon")
(maintainers "Jérôme Vouillon <jerome.vouillon@gmail.com>")
(source (github ocaml-sdks/anthropic))
(documentation https://ocaml-sdks.github.io/anthropic/)
(maintenance_intent "(latest)")

(package
 (name anthropic-api)
 (synopsis "Bindings for the whole Claude API, generated from Anthropic's OpenAPI specification")
 (description "All of the Claude API's operations, one module per group (Anthropic_api.Messages, Anthropic_api.Models, Anthropic_api.Files, ..., their beta versions and the Admin API), with a type and a jsont codec for each schema. An operation describes a request and decodes its response, without I/O: run it with anthropic-api-lwt, anthropic-api-eio or anthropic-api-async. anthropic-api.stream rebuilds a message from the events of its stream.")
 (tags (anthropic claude llm openapi))
 (depends (ocaml (>= 4.14)) dune (openapi-runtime (>= 0.1.0)) (jsont (>= 0.4.0)) (bytesrw (>= 0.1.0)) (ptime (>= 1.2.0))))

(package
 (name anthropic-api-lwt)
 (synopsis "Run the Claude API's operations with Lwt, natively and in JavaScript")
 (description "openapi-lwt with the Claude API's base URL, version, key, retry rules and timeout, and streamed messages. openapi-lwt is a dune virtual library: link one of openapi-lwt-curl, openapi-lwt-cohttp (native) or openapi-lwt-js (js_of_ocaml / wasm_of_ocaml).")
 (tags (anthropic claude lwt))
 (depends (ocaml (>= 4.14)) dune (anthropic-api (= :version)) (openapi-runtime (>= 0.1.0)) (openapi-lwt (>= 0.1.0)) (lwt (>= 5.7.0))))

(package
 (name anthropic-api-eio)
 (synopsis "Run the Claude API's operations with Eio")
 (description "openapi-eio (cohttp-eio, with TLS from tls-eio) with the Claude API's base URL, version, key, retry rules and timeout, and streamed messages.")
 (tags (anthropic claude eio))
 (depends (ocaml (>= 5.1)) dune (anthropic-api (= :version)) (openapi-runtime (>= 0.1.0)) (openapi-eio (>= 0.1.0)) (eio (>= 1.0)) (cstruct (>= 6.0.1))))

(package
 (name anthropic-api-async)
 (synopsis "Run the Claude API's operations with Async")
 (description "openapi-async with the Claude API's base URL, version, key, retry rules and timeout, and streamed messages. A program links openapi-async's backend too: openapi-async-curl, with libcurl.")
 (tags (anthropic claude async))
 (depends (ocaml (>= 5.1)) dune (anthropic-api (= :version)) (openapi-runtime (>= 0.1.0)) (openapi-async (>= 0.1.0)) (async_kernel (>= v0.16))))
