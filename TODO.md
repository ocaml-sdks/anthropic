# To do

The work planned on the Anthropic SDK. A finished item is deleted from
this list: [CHANGES.md](CHANGES.md) says what was done. The work on the
generator and the runners is in
[openapi-gen's list](https://github.com/ocaml-sdks/openapi-gen/blob/main/TODO.md).

## Release

- **Release 0.1.0**, with openapi-gen.

## Bindings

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

- **`checks/live/files_batch_check`** (a file, and a billed batch of two
  short messages) has not been run against the API yet.
