# Hand off a change to another agent

Use `agent plan` when you need an explicit answer about missing tests for
a set of paths. Use `agent verify` for fresh execution evidence. The caller
chooses the project and mode. A request can select paths but grants no
permission to execute code.

## Plan a concrete change

From the Sangulum Build checkout, [the example request](../../../../examples/agent-request.json)
describes an edit to the parser.

```json
{"schema_version":1,"changed":["src/parser.blood"],"max_bytes":16384}
```

```sh
sangulum agent plan --project fixtures/diamond --json < examples/agent-request.json
```

Supply one UTF-8 object on stdin, at most 1 MiB. Both modes require
`--json`. Determine the complete change independently. Include both names
of a rename. `changed` must be a nonempty array of project-relative paths.
For planning the optional fields are `max_bytes` and `manifest_id`.
For verification the trusted caller may also add a fresh private
[`subscription`](../../../../docs/cli.md#control-a-verification) to query
or cancel its own job. Keep it out of handoffs, command arguments and logs.
Only the successful verification report supplies execution evidence.

Read the response in this order.

1. Check the exit status, `schema_version: 1`, `operation: "agent"`,
   requested `mode` and `ok`. On failure, read `error.code` first.
2. Compare `changed`, `targets`, `excluded`, `undeclared` and `missing_tests`
   with the real edit. Excluded files get no coverage. A test declaration
   alone tells you nothing about line or branch coverage.
3. Inspect `tests` and `actions`. Here `compiler` and `parser` are affected,
   but the selected actions include `compiler:test`, `core:test` and
   `parser:test`. The core is a prerequisite. These are action IDs. A test
   action can run multiple test cases.
4. Check `omitted`. The budget applies only to the `explanations` array
   (2 to 1048576 bytes, default 16384). Setting it to 2 here yields
   `[]` and `omitted: 2` with all actions still present. Increase it or
   run `sangulum explain compiler --project fixtures/diamond --changed src/parser.blood`.

## Verify the reviewed selection

Keep the source revision and local edits fixed and check them separately.
`manifest_id` identifies the bytes of the manifest and its lists only.
For a handoff, carry forward the ID from the accepted plan. A newly
computed ID on the receiving side would miss a change in transit.

For example, retain the successful plan in Bash and inspect its contents.

```sh
plan=$(sangulum agent plan --project fixtures/diamond --json < examples/agent-request.json) &&
  printf '%s\n' "$plan"
```

Only after reviewing the plan and confirming that [execution](verify.md)
is authorized on this trusted checkout, construct a request with `jq`
from the reviewed fields. This example uses the default explanation budget.

```sh
request=$(printf '%s\n' "$plan" | jq -ce '
  select(.schema_version == 1 and .operation == "agent" and .mode == "plan" and .ok == true)
  | {schema_version, changed, manifest_id}
') &&
  printf '%s\n' "$request" | sangulum agent verify --project fixtures/diamond --json
```

Require exit 0 and a successful `verify` response for that selection.
Read each test action's counts and the returned `artifacts`. Never execute
a returned `command` array as shell input.

## Respond to refusals

| Code | What to do next |
| --- | --- |
| `invalid_request` or `unsupported_version` | Check for extra or duplicate keys, wrong types, absolute paths and invalid limits. Send schema version 1. |
| `stale_base` | Review the modified manifest and lists. Plan again before accepting a new ID. |
| `missing_coverage` | Look for unknown paths, no affected target, or affected targets without a test of their own. An attached test on a consumer cannot fill the library's gap. The reply can include a plan even in verify mode. No commands ran. |
| `undeclared_source` | Correct the [file declarations](manifest.md#fix-a-refused-plan). Project validation can fail before the coverage check. |

Compare the [two C requests](../examples/first-build.md#try-a-stricter-question)
or consult the [v1 schema](../../../../docs/agent-v1.schema.json) for integrations.
