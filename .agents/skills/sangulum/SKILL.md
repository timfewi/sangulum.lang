---
name: sangulum
description: Use the Sangulum Build CLI to write or fix BUILD.sangulum and its .files lists, trace affected targets, plan builds, verify tests, diagnose cache misses, or work with sangulum agent and sangulum lang.
---

# Sangulum Build

A **target** names a result in `BUILD.sangulum`. A **rule** turns it into
build or test actions. If `hello` needs `greeting`, editing `greeting` can
affect both. Planning `hello` also selects its prerequisite `greeting`.

## Start in the right project

Find the directory containing the relevant `BUILD.sangulum`. Run there or
pass `--project DIR` to Build. Name changed files relative to that directory.
For `sangulum lang`, pass the manifest path directly or use stdin for `fmt`.
Starting a new project? [Describe the first target](references/manifest.md#start-with-one-target)
using the project's existing sources and tests.

Check `sangulum --version` and `sangulum --help` against the project's pin.
These examples use Build 0.3.1. On Linux with Nix flakes, choose the
command that matches the directory you are in.

- In a project without its own pin, `nix run github:timfewi/sangulum.build -- lang graph BUILD.sangulum`
  lists the targets without installing a profile.
- In the Sangulum Build checkout, `nix run . -- plan sangulum-lang` uses
  the checkout's package even if `build/` contains an older binary.
  For a full walkthrough, [build and test a small program](examples/first-build.md).

## Choose a command

These names come from [hello-c](../../../examples/hello-c/BUILD.sangulum).
Substitute the target and paths from your project. In the last row,
`request.json` is a [change request](examples/requests/program.json).

| Goal | Command from the project root |
| --- | --- |
| Discover target names and dependencies | `sangulum lang graph BUILD.sangulum` |
| Find the declaration of a file | `sangulum lang owners BUILD.sangulum src/main.c --json` |
| See the effect of one edit | `sangulum affected --changed src/main.c --json` |
| Trace the reason for one target | `sangulum explain hello --changed src/greeting.c` |
| Inspect exactly what would run | `sangulum plan hello --json` |
| Check the uncommitted changes | `sangulum plan --since HEAD --json` |
| Build and test a trusted target | `sangulum verify hello --stats --json` |
| Require tests for each affected target | `sangulum agent plan --json < request.json` |

For `plan` and `verify`, choose a target **or** a change set. Repeat
`--changed PATH` for several paths. Combine it with `--since REF` when needed.
Use the same selection when going from planning to execution.

- **Inspect** with `affected`, `explain` or `plan` without executing project code.
  Review `undeclared` and `excluded`. An empty plan can succeed with zero tests.
- **Execute** with `verify` or `agent verify` only for a trusted Git checkout
  with a commit, when execution is in scope. Engine workspaces run code as your user.
  Keep state private and outside the checkout and Git metadata.
- **Report** which paths or target you checked, which actions actually ran,
  which builds were reused and what remains uncovered. For Build JSON, require
  exit 0, the expected operation and `ok: true`. Only report tests as passed
  when the verification result includes fresh test counts.

## Read only the guide that fits

| Task | Guide |
| --- | --- |
| Trace a dependency, select a branch or handle a rename | [Changes and plans](references/changes.md) |
| Create a target or fix an undeclared file | [Manifests and file lists](references/manifest.md) |
| Pick entries, inputs and tests for a particular compiler | [Rules by language](references/rules.md) |
| Diagnose failed tests, cache misses or missing outputs | [Verification and reuse](references/verify.md) |
| Pass a versioned change request between agents | [Agent requests](references/agent.md) |
| Compare manifests, apply a granted edit or check merge impact | [Language tools](references/lang.md) |
