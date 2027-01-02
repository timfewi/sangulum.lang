<p align="center">
  <img src="docs/logo.svg" width="96" height="96" alt="">
</p>

<h1 align="center">Sangulum Build</h1>

<p align="center">
  <strong>A deterministic build system designed for autonomous coding agents.</strong>
</p>

<p align="center">
  <a href="https://github.com/timfewi/sangulum.build/actions/workflows/ci.yml"><img src="https://github.com/timfewi/sangulum.build/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI status"></a>
</p>

Sangulum Build reads [`BUILD.sangulum`](fixtures/diamond/BUILD.sangulum), works out which
targets a file change affects, explains why, and plans or runs their builds and tests.

[![Terminal output for the Diamond example: three builds reused, five fresh tests passed](docs/terminal.svg)](docs/cli.md#terminal-progress)

- **Know what changed.** `affected` lists the targets an edit can change and
  `explain` shows the dependency path that leads there.
- **No forgotten sources.** For each language with a target, `plan` and `verify` refuse
  sources that are neither declared nor excluded, and suggest where they belong. They look where the
  [rules](docs/manifest.md#excluded-files) of a language expect its sources.
- **Deterministic answers.** The same manifest gives the same plan, byte for byte,
  in every directory and in any declaration order.
- **Made for machines.** `--json` prints one JSON object for an agent to read.
- **Reuse with checks.** `verify` reuses an eligible build only when its recorded
  inputs match, and it runs every test again.

> [!WARNING]
> **0.3.1 is still in development and has not reached alpha.**
> The manifest format and CLI may change. Use `verify` only with
> [trusted projects](SECURITY.md).

Every language uses the same fields, checks and reports, and one manifest can mix them.

| Language | Rules | [C sources](docs/manifest.md#native-code) | [SQLite](docs/manifest.md#native-code) | Example |
| --- | --- | --- | --- | --- |
| [Blood](https://github.com/anomalyco/blood) | `blood-program`, `blood-library`, `blood-test` | `native ["c"]` | No | [hello-blood](examples/hello-blood) |
| [C](docs/manifest.md#c-and-c-programs) | `c-program`, `c-library`, `c-test` | Always | `native ["sqlite3"]` | [hello-c](examples/hello-c) |
| [C++](docs/manifest.md#c-and-c-programs) | `cpp-program`, `cpp-library`, `cpp-test` | Always | `native ["sqlite3"]` | [hello-cpp](examples/hello-cpp) |
| [Go](docs/manifest.md#go-programs) | `go-program`, `go-library`, `go-test` | `native ["c"]` | `native ["c", "sqlite3"]` | [hello-go](examples/hello-go) |
| [Java](docs/manifest.md#java-programs) | `java-program`, `java-library`, `java-test` | No | No | [hello-java](examples/hello-java) |
| [Nix flakes](docs/manifest.md#nix-flakes) | `nix-build`, `nix-check` | Through Nix | Through Nix | [flake](examples/flake) |
| [Rust](docs/manifest.md#rust-programs) | `rust-program`, `rust-library`, `rust-test` | Always | `native ["sqlite3"]` | [hello-rust](examples/hello-rust) |

The reference lists the remaining [differences](docs/manifest.md#languages).
The [library and test example](docs/manifest.md#libraries-and-standalone-tests)
shares sources between two programs and tests a Go package on its own.
Try `sangulum plan suite --project fixtures/libraries`.

With a locked Nix flake, use `list "flake.files"` to share inputs across
targets. Run `sangulum plan greeting --project examples/flake` to see the
package, the check and its fresh rebuild. Nix owns the store outputs.

## Installation

On Linux, Nix with flakes installs `sangulum`, `sangulum-lang` and `sangulum-engine` together with the
compilers for all languages. The CPU needs x86-64-v3.

```sh
nix profile install github:timfewi/sangulum.build
sangulum verify TARGET --project DIR
```

Or run it once with `nix run github:timfewi/sangulum.build -- --help`. No variable has to be
set. The state goes to `sangulum-build` in `$XDG_STATE_HOME`, else in `~/.local/state`. The
[reference](docs/cli.md#installation) shows how to use compilers of your own.

## Getting started

These steps use the source and its development shell.

```sh
git clone https://github.com/timfewi/sangulum.build.git
cd sangulum.build
nix develop
just build
```

The development shell puts `build/` on `PATH` and provides Blood 0.0.30,
Clang 23.1.7, Go 1.27.5, OpenJDK 25.0.5.1, Rust 1.100.1 and [Sangulum Engine](https://github.com/timfewi/sangulum.engine).
`sangulum` is the command for everything. `sangulum --help` lists what it can do, `sangulum engine` reaches
the Engine and `sangulum lang` the tools for manifests.

For Rust projects, run `sangulum verify hello --project examples/hello-rust --stats` twice.
The second run reuses the build and runs the tests again. The [crate cache](docs/reuse.md#compiled-rust-crates)
also works with vendored dependencies in the Nix store.

Now ask why editing the parser affects the compiler.

```sh
sangulum explain compiler --project fixtures/diamond --changed src/parser.blood
```

```text
compiler is affected by changes to inputs of parser: src/parser.blood
path from the edit: parser, compiler
```

An agent can ask for the same kind of answer as JSON.

```console
$ sangulum affected --changed src/parser.blood --project fixtures/diamond --json
{"schema_version":1,"operation":"affected","ok":true,"targets":["compiler","parser"],"excluded":[],"undeclared":[],"reason":"input_changed"}
```

In your own project, one command builds and tests all that your branch affects.

```sh
sangulum verify --since origin/main
```

Git names the changed files, also those that you have not committed. The answer lists the ones that no target uses:
those that the manifest excludes and those that it does not know. If one of them is a
[forgotten source](docs/manifest.md#excluded-files), the request stops. The
[command line](docs/cli.md#targets-of-a-change) describes the details and all errors.

For a handoff, send the changed paths as a [versioned request](docs/cli.md#agent).
Try the two modes on the same checkout. Only the second runs commands.

```sh
sangulum agent plan --project fixtures/diamond --json < examples/agent-request.json
sangulum agent verify --project fixtures/diamond --json < examples/agent-request.json
```

For long builds the caller can add a private `subscription` to the verification
request. Use [`agent status` or `agent cancel`](docs/cli.md#control-a-verification)
with that subscription to check or stop just that caller's job. Other agents
sharing the same build can still finish and run their own tests.

### Try an incremental build

In a terminal, [live progress](docs/cli.md#terminal-progress) shows what's
running in parallel. The bar advances as actions finish. Run the same
verification twice to see builds move from `built` to `reused` while the
tests run again. `just build` shows each stage of the self-build, including
the time and result of each action.

Each language has an example with the same target. They need only the standard
library of the language. Set `example` to `hello-blood` or `hello-go` and use a
fresh private state directory, so that the first build starts without a cache.

```sh
example=hello-blood
export SANGULUM_BUILD_HOME="$(mktemp -d)"
sangulum plan hello --project "examples/$example" --json
sangulum verify hello --project "examples/$example" --keep-outputs demo
"$SANGULUM_BUILD_HOME/outputs/demo/build/hello"
sangulum verify hello --project "examples/$example" --stats
```

The program prints `Hello, Sangulum!`. The second verification reports
`hello:build: reused (cache_hit)` and `hello:test: executed (tests_always_run)`.
Edit the main source and verify again to rebuild the executable. An edit of
`main_test.go` alone reruns the Go tests against the same build. Blood compiles every
file of its package, so an edit of `src/main_tests.blood` also rebuilds.
[Incremental planning](docs/reuse.md#incremental-planning) keeps the last
successful input snapshot for each project and target. Add `--stats --json`
to distinguish planning work, cache hits and fresh commands.

Run `sangulum verify hello --project examples/hello-go` from two worktrees
with the same private `SANGULUM_BUILD_HOME`. The requests can share a build,
and each runs its own tests. Under load, the worktrees
[take turns starting commands](docs/reuse.md#concurrent-requests).
To share at most two command slots, set `SANGULUM_BUILD_IO_SLOTS=2` in
both shells. You can also set a memory budget in MiB with
`SANGULUM_BUILD_MEMORY_MIB`. Build estimates 512 MiB per command.

### Try C and SQLite

The [native example](examples/hello-sqlite) is a Go program with
`native ["c", "sqlite3"]`. It reads a C header, embeds a message
and asks the linked SQLite library for its version. The Nix shell provides
Clang, SQLite and `ccache` for sharing C objects between workspaces.

```sh
export SANGULUM_BUILD_HOME="$(mktemp -d)"
sangulum verify hello --project examples/hello-sqlite --keep-outputs demo
"$SANGULUM_BUILD_HOME/outputs/demo/build/hello"
sangulum verify hello --project examples/hello-sqlite
```

The second request reuses the executable and runs the SQLite test again.
Edit `include/name.h` or `message.txt` to trigger a rebuild. Keep CGo include
paths inside the project. An absolute `#cgo` include path disables reuse.
For standalone C and C++,
`verify` lets parallel commands share an object as soon as the compiler finishes. The
[Ichnora benchmark](docs/reuse.md#local-ichnora-benchmark) measures the same
workflow on a larger project with vendored dependencies.

## Commands

| Command | Answers or does | Needs Engine |
| --- | --- | --- |
| `affected` | Which targets can this change affect? | No |
| `explain` | Why is this target affected? | No |
| `agent` | Which tests does this change select, and is coverage missing? | Only in verify mode |
| `plan` | Which build and test steps would run? | No |
| `verify` | Build and test a target | Yes |
| `engine` | Check the Engine or run one of its commands | Yes |
| `lang` | Format, compare and edit manifests | No |

## Checking exact-file impact

The [Lean reference](proof/README.md) checks the declared impact of exact
file changes. The planner also matches overlapping paths. Run `just verify`
in the default development shell for all checks. It enters `nix develop .#proof`
automatically for `just proof-test` and `just differential`. Normal builds
and both production executables need no Lean installation.

Lean verifies the reference algorithm against its mathematical
specification. Differential testing compares the Blood implementation
against that verified reference. The Blood implementation itself is
not formally verified unless a separate refinement proof establishes
that connection.

## Documentation

- [Sangulum skill](.agents/skills/sangulum/SKILL.md) for coding agents,
  with a [first build](.agents/skills/sangulum/examples/first-build.md) to try
- [Commands](docs/cli.md)
- [Manifest, rules and languages](docs/manifest.md)
- [Reuse and incremental builds](docs/reuse.md)
- [Formatting and checking edits](docs/language/README.md)
- [Changelog](CHANGELOG.md)

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Report security problems as described in
[SECURITY.md](SECURITY.md).

## License

Copyright 2026 Tim Witter

Licensed under the [Apache License, Version 2.0](LICENSE). See [NOTICE](NOTICE)
for attributions. The bundled
[Blood skill](.agents/skills/blood/SKILL.md) comes from
[anomalyco/blood](https://github.com/anomalyco/blood/tree/v0.0.30/skills/blood)
under the [MIT license](.agents/skills/BLOOD-LICENSE.txt).
