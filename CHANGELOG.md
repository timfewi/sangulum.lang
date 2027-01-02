# Changelog

User-visible changes appear here, newest first. For older entries, see
`git log -p -- CHANGELOG.md`. The [size limit](CONTRIBUTING.md#changelog) is 8 KiB.

## Unreleased

## [0.3.0] - 2027-01-02

### Added

- [Check or cancel](docs/cli.md#control-a-verification) one agent verification while other callers sharing its builds continue.

## [0.2.5] - 2027-01-02

### Added

- Set [memory and I/O budgets](docs/reuse.md#concurrent-requests) for concurrent builds and tests.

## [0.2.4] - 2027-01-02

### Changed

- Projects sharing a private state directory [take turns starting commands](docs/reuse.md#concurrent-requests)
  when several requests compete for the same slots.

## [0.2.3] - 2027-01-02

### Fixed

- Reuse Rust crates vendored in the Nix store.
- Skip reuse for CGo flags with host paths.

## [0.2.2] - 2027-01-02

### Fixed

- `verify` names missing Blood test tools before starting workspaces.
- C and C++ builds and tests can share objects on a cold request with `ccache`.

## [0.2.1] - 2027-01-02

### Fixed

- `just verify` runs Lean proofs and differential tests in the pinned proof shell, even when the default development shell has no Lean on `PATH`.

## [0.2.0] - 2027-01-01

### Added

- [Nix flake targets](docs/manifest.md#nix-flakes) build locked packages and checks. Verification compares fresh rebuilds with the original derivation and its store outputs.

## [0.1.1] - 2027-01-01

### Added

- The bundled [Sangulum skill](.agents/skills/sangulum/SKILL.md) guides coding agents through planning changes, verifying builds and spotting gaps in test coverage.

## [0.1.0] - 2027-01-01

### Added

- [Agent requests](docs/cli.md#agent) select tests, explain the affected targets within a byte budget and optionally verify them. Unknown paths, missing tests and a changed manifest can stop a handoff before any command runs.

## [0.0.27] - 2027-01-01

### Removed

- Removed the archived Diamond agent benchmark and its scoring tools. The current example remains in [fixtures/diamond](fixtures/diamond).

## [0.0.26] - 2027-01-01

### Changed

- Build and its `blood` cache now use Blood 0.0.30.

## [0.0.25] - 2026-12-31

### Changed

- Unchanged tests in C, C++ and Java run again [without a compiler](docs/reuse.md#compiled-tests), as those in the other
  languages do. Build keeps their programs under a key of all inputs and tools. Every test still runs on each request.
- With tools of your own for C, C++ and Java, a directory in `SANGULUM_C_V1_PATH` needs `tar`, or nothing is reused. To
  keep compiled tests, it has to be GNU `tar`.

## [0.0.24] - 2026-12-31

### Changed

- Builds are [reused](docs/reuse.md#build-reuse) if they match any record in the state directory and not only the latest
  one of the target. So an edit that you take back or a branch that you return to does not build again what was built before.

## [0.0.23] - 2026-12-31

### Changed

- Java targets start their commands faster. Build compiles the
  [program behind the Java rules](docs/reuse.md#compiled-java-rules) once and keeps it in the state directory, instead of
  letting Java compile it for each command.

## [0.0.22] - 2026-12-31

### Changed

- `verify` and `--since` for a project without a Git commit fail with the new code
  [`missing_commit`](docs/cli.md#error-codes) and say what to do. Before, the code was `engine_unavailable` or `usage`.

## [0.0.21] - 2026-12-31

### Added

- `sangulum verify --since origin/main` verifies [everything that a change affects](docs/cli.md#targets-of-a-change)
  in one plan. `--since` takes the files from Git, also new ones that nobody committed, and works for `affected`,
  `explain`, `plan` and `verify`. Without `TARGET`, `plan` and `verify` take all affected targets.

### Changed

- `affected` and `explain` list files that the manifest excludes in `excluded` and no longer in `undeclared`.

## [0.0.20] - 2026-12-31

### Changed

- `verify` reuses the passed check of a [library without an output](docs/reuse.md#build-reuse) like any other build,
  and it counts in `build_hits` and `build_misses`. The reason `source_check` is gone.

## [0.0.19] - 2026-12-31

### Changed

- Blood programs with `native ["c"]` are [reused](docs/reuse.md#build-reuse), so a package can have C sources, flags
  and any other field. Without C, packages with FFI symbols, a `version` or other capabilities are reused as well.
- Code for the processor of the host, such as with `-march=native`, is always built again.

## [0.0.18] - 2026-12-31

### Added

- Java has the same rules as the other languages: `java-program`, `java-library` and `java-test`
  [build and test Java sources](docs/manifest.md#java-programs) with resources and archives. A program is one `.jar`
  file that `java -jar` starts, and builds are reused. The package and the development shell include OpenJDK 25. With
  a JDK of your own, set `SANGULUM_JAVA_V1_PATH`.

## [0.0.17] - 2026-12-31

### Fixed

- Tests in C, C++, Rust or a target with `native` can read `/proc`, also from a program that they start. Before, a
  Blood program that a test started could not open its own store. Builds still cannot read it.

## [0.0.16] - 2026-12-31

### Added

- Rust keeps [compiled crates](docs/reuse.md#compiled-rust-crates) across requests and projects. In a test with 62 small
  dependencies, repeated and edited builds took 30 to 72 percent of the time of 0.0.15, while first ones can take
  longer. With compilers of your own, `SANGULUM_RUST_V1_PATH` now also needs `find`, `xargs`, `grep` and `sed`.
  Without them nothing is reused.

### Fixed

- Rust tests run if the path of the state directory has a space.
- Rust targets work with `,`, `]` or `{` in the path of the project or the state directory, and a double quote in the
  path of a source is refused with a hint.

## [0.0.15] - 2026-12-31

### Changed

- The package and the development shell have Sangulum Engine 0.1.10. `sangulum engine prepare --recipe blood-v1
  --reuse artifact` now shares equal builds. With the tools of the package, each one ran again before, with the
  reason `unverified_toolchain`. `--brief` shortens the answers of the Engine, and its errors after typical mistakes
  name the next step.

## [0.0.14] - 2026-12-31

### Added

- Rust has the same rules as the other languages: `rust-program`, `rust-library` and `rust-test`
  [build and test Cargo packages](docs/manifest.md#rust-programs), also in workspaces and with vendored dependencies.
  Builds are reused, and all tests of a crate must run. The package and the
  development shell include Rust. With compilers of your own, set `SANGULUM_RUST_V1_PATH`.

## [0.0.13] - 2026-12-31

### Changed

- The package and the development shell have Sangulum Engine 0.1.3.

### Fixed

- The package works if another `tar`, `cp`, `chmod` or `find` is on `PATH`, such as those of BusyBox. It also has the
  license files.

## [0.0.12] - 2026-12-31

### Added

- `nix profile install github:timfewi/sangulum.build` [installs](docs/cli.md#installation) all programs with the
  compilers for every language. Nothing has to be set.

### Changed

- `SANGULUM_BUILD_HOME` is optional. The state goes to `sangulum-build` in `XDG_STATE_HOME` or `~/.local/state`.

## [0.0.11] - 2026-12-31

### Added

- `sangulum engine COMMAND` runs a command of the Engine and `sangulum lang COMMAND` one of `sangulum-lang`, so
  one program reaches everything. Arguments, output and exit status pass through unchanged.
- [Help](docs/cli.md) in groups with a page for each command, and `--version`. An unknown command names the
  program that has it.

### Changed

- The program of the Engine is `sangulum-engine` since its version 0.1.1. Build also finds it beside `sangulum`
  or on `PATH`, so `SANGULUM_ENGINE` is optional.
- Messages about wrong usage say "command" instead of "operation" and name the page that helps. JSON keeps the
  field `operation`.

## [0.0.10] - 2026-12-31

### Changed

- Go programs with embedded data and other files that are no sources are reused, also with vendored
  licenses. Blood and Go targets are reused even if they need a target in another language.
