# To do

The work planned on the Anthropic SDK. A finished item is deleted from
this list: [CHANGES.md](CHANGES.md) says what was done. The work on the
generator and the runners is in
[openapi-gen's list](https://github.com/ocaml-sdks/openapi-gen/blob/main/TODO.md).

## Release

- **Release 0.1.0**, with openapi-gen.

## Bindings

- **The beta headers that operations require.** 193 operations, such as
  those of managed agents (`managed-agents-2026-04-01`), fail unless the
  request's `anthropic-beta` names their beta, which the specification
  gives as `x-anthropic-beta-required`. Anthropic's SDKs add it to the
  caller's own betas; here the caller must pass it in `?anthropic_beta`.
  The generator could send it, from a profile hook for an operation's
  constant headers (which Google's SDK has asked for too).
- **Batch results**, `Messages.batches_results`, come as a string of
  JSON lines: decode them into results, and stream them with `download`
  for large batches.
- **Type names.** A type that several schemas share is named after the
  first that the generator meets: the tools of `Create_message_params`
  are `Count_message_tokens_params_tools_item.t`, and `Model_info`'s
  lifecycle is `Beta_model_info_lifecycle.t`. Names after the schema
  where the type is defined, or aliases in the group's module, would
  read better.
- **Required members with a default**, such as a `tool_use` block's
  `caller` (`{"type": "direct"}`), fail to decode when absent: the
  default could stand in.
- **Optional members that may be null** take `option` values in `make`
  (`~properties:(Some j)`): `?properties:j`, with null only on request,
  would be easier.
- **Bedrock**: the operations of managed agents on Amazon Bedrock have
  not been tried, with a Bedrock API key as a bearer token at
  `https://bedrock-mantle.REGION.api.aws/anthropic`. Requests signed with
  AWS credentials (SigV4) are not supported.

## Checks

- **`checks/live/stream_check`** (billed, a few hundred tokens) has not
  been run against the API yet.
- **Live checks of files and batches**: an upload, its download, a small
  batch and its results.
