# Reuse and incremental builds

`verify` keeps what it learned in the private state directory, `SANGULUM_BUILD_HOME` or its
[default](cli.md#verify). The next request takes over each build for which it finds a matching record and an intact
artifact, see [build reuse](#build-reuse), and runs all others whose prerequisites succeed. It never
takes over the result of a test, so each of them runs again under the same condition. `plan`, `affected` and `explain` neither read nor write
this directory.

| Directory | Contents |
| --- | --- |
| `incremental/` | The last successful [computation](#incremental-planning) of each project and target |
| `index/`, `objects/` | The records and bytes of [finished builds](#build-reuse) and [compiled tests](#compiled-tests) |
| `blood-cache/`, `ccache/`, `cgo-cache/`, `go-cache/` | Caches that the [compilers](#build-reuse) manage themselves |
| `java-cache/` | The [compiled program of the Java rules](#compiled-java-rules) |
| `rust-cache/` | [Compiled crates](#compiled-rust-crates) |
| `jobs/` | Locks for [concurrent requests](#concurrent-requests) |
| `outputs/` | Copies that [`--keep-outputs`](cli.md#keeping-executables) made for you |

## Nix store

For [Nix flakes](manifest.md#nix-flakes) every request invokes Nix on the declared files.
The Nix store owns substitution and reuse. Sangulum keeps no copy or cache entry for a
store path, so `--keep-outputs` does not publish it. A build reports `executed` with
`nix_store` even on a warm store. Verification counts a test only after `--rebuild`
succeeds for the same derivation and named outputs. On a cold store the first build
establishes the comparison result, so the top-level check can run twice.

## Incremental planning

`verify` remembers the last successful computation for each canonical project
directory and requested target. Use the same private state directory for
both requests, including when you start a new process.

```sh
export SANGULUM_BUILD_HOME="$(mktemp -d)"
sangulum verify compiler --project fixtures/diamond --stats
sangulum verify compiler --project fixtures/diamond --stats --json
```

Build reads and checks the current manifest and all declared paths. It
can reuse the file ordering and the exact topological action order after
validating their positions against the new graph. Rules still produce the
commands and select the files. A separate reverse index drives invalidation
and the ready queue. The index must match all current dependency edges.

Each selected file is captured and hashed again. Unchanged paths, bytes,
command, dependencies and identified tools allow reuse of the aggregate
input key. An edit invalidates its readers and propagates through build
dependencies. A missing declared file still fails validation. A rename
changes both names. A standalone test contributes its verdict as a gate
and keeps its inputs private. A test-only Go edit can leave a build
unchanged. Blood still compiles every staged source in its package.

State lives in `incremental/`, separately from `index/` and `objects/`.
Each record is versioned, bound to its project and target, checked for
integrity and limited to 16 MiB. Build writes a private file and renames
it after verification, cleanup and requested output publication succeed.
A concurrent writer may replace the latest snapshot. Missing, damaged,
incompatible or unavailable state falls back to fresh computation. A
failed write leaves the verification result intact. `plan`, `affected`
and `explain` need no state and write nothing.

`--stats` adds a text summary. With `--json` it adds a `stats` object
on success and `check_failed`. Without this option the response is unchanged.

| Field in `stats` | Meaning |
| --- | --- |
| `state`, `stored` | Read outcome (`missing`, `loaded`, `invalid`, `incompatible`, `unavailable`) and whether a valid snapshot was retained for this result. |
| `sources_reused`, `order_reused`, `changes.reverse_reused` | Validated file ordering, action ordering and reverse edges. |
| `changes.changed_files` | Count of new, changed and removed selected files. |
| `changes.invalidated`, `changes.reused`, `changes.removed` | Action IDs with recomputed keys, retained keys and actions that left the plan. |
| `planning_ns`, `invalidation_ns` | Time for validation, snapshot reading and expansion, then for comparison and key computation. File capture and Engine setup fall outside these timers. |
| `commands`, `peak_commands` | Started commands and maximum number in flight in this request. |
| `build_hits`, `build_misses` | Reused or joined builds and fresh build commands, both also for libraries without an output. |

A reused key can still lead to a build if its artifact is missing or damaged.
A test with a reused key still executes and must provide fresh evidence.

## Build reuse

Run the same command twice with one private `SANGULUM_BUILD_HOME`.

```sh
sangulum verify compiler --project fixtures/diamond
sangulum verify compiler --project fixtures/diamond
```

With eligible tools the second run reports `core:build: reused (cache_hit)`.
Every test still runs. Editing the parser rebuilds the parser and compiler.
The core and formatter remain reusable. Changing an undeclared README has
no effect on the staged files.

A library without an output is a build as well. Build keeps a record that its sources passed the check and reuses it
under the same conditions as an executable: the target is eligible, all parts of its key are the same and the record is
intact. Otherwise the compiler runs again. A failed check leaves no record, so sources with an error are checked on
every request.

A record, also that of an executable, says that the command succeeded once with this key. If the stored object is gone,
the command runs again. Should it fail then, for whatever reason, the record stays and counts again as soon as an object
with the same bytes is back. As with every reused build, warnings of the compiler only appear when it runs.

The Engine's shared recipe builds a committed package at its default entry
point. Build selects explicit entry points and includes working-tree edits,
so it checks its own local records. A Blood target is eligible if Blood, Clang,
`env`, the shell and all other tools lie in the immutable Nix store and one of
these holds:

- It has `native ["c"]`. Then it can only read what the key covers, as described below, so the package may have
  C sources, compiler flags and any other field. If `package.blood` names an absolute path, the target is always
  built again.
- It is a single package for Blood 0.0.30 with an empty lock and `src: "src"`, such as
  [Diamond](../fixtures/diamond/package.blood). Its file has no other fields than `name`, `version`, `toolchain`,
  `src`, `entry`, `caps`, `test_caps` and an `ffi` with `symbols` alone. Files in sibling directories, including
  nested test fixtures, count for the key, and so do sources and module files of other languages that a dependency
  brings along. Workspaces, dependencies, other fields and unknown attributes trigger fresh builds.

A Blood build that has to run again does not start from nothing. The compiler
keeps the objects of single modules in the private `blood-cache/` directory,
which all workspaces share, and only compiles what an edit affects. It checks
each object before it takes it over and removes the oldest ones above 1 GiB.
Tests compile faster in the same way, but all of them still run. With mutable
tools, or if the directory cannot be kept private, every command gets an empty
cache. So does a target with [`native`](manifest.md#native-code), because the compiler
would have to list all directories above a shared one, which the read
restriction below does not allow.

To reuse the two CLI binaries during development, run the following in
`nix develop` at the repository root after `just build`.

```sh
export SANGULUM_BUILD_HOME="$(mktemp -d)"
sangulum verify sangulum-lang
sangulum verify sangulum-lang
```

The second request reports two `cache_hit` builds and executes both test
suites afresh. For the reproducibility check, `just build` continues to use
two independent state directories and compare the resulting bytes.

For Go, executable reuse requires Go and `env` on an immutable Nix store
path on Linux. Go sources, module files, embedded data and other files are eligible
inputs. Assembly (`.s`, `.S` and `.sx`), `.syso` objects and SWIG interfaces cause a fresh
invocation, because they can read files that no target declares or need a linker of
the host. A test-only edit leaves the Go build inputs unchanged.
Go manages its own compilation cache in the private `go-cache/` directory,
separate from the artifact budget. Mutable tools, one of these inputs or an
unavailable private cache directory give the command a temporary cache.

For Go with [`native`](manifest.md#native-code), the executable key covers every staged path and byte,
the compiler and Go toolchain, the build tag and the exact compile and link
settings. With `sqlite3` it also covers the resolved header and shared library
in the immutable Nix store. Go's own cache lives in the private `cgo-cache/` directory, separate
from `go-cache/` and the object budget. An input digest in `CGO_CFLAGS` and in
the `-asmflags` of `GOFLAGS` also invalidates native compilation and Go assembly when a header
outside a package or a linked archive changes. The standard library stays cached.

A `#cgo` flag such as `-I/opt/include` can make even a relative include depend
on the host. Build skips artifact and compiler reuse for a command when a
`#cgo` line contains `/`, `..` or a backslash after the directive, ignoring
the prefix `${SRCDIR}/`. This conservative check also catches some relative
paths. It does not isolate the host filesystem.

A Rust target is eligible if the shell, `env`, Cargo, `rustc`, the C compiler, the Unix tools of its script and SQLite
lie in the immutable Nix store. Its key covers every staged path and byte, all these tools and the exact
command. An edit of an integration test with the word `test` leaves the program as it is, one of a unit test does
not. If a file called `build.rs` has a string that starts with an absolute path or has one behind `=`, the target is
always built again, because the script could ask for a file of the host. As in C, this search for the usual spellings
helps but is no guarantee, and it leaves out macros and build scripts with another name. Compiled crates have
[a cache of their own](#compiled-rust-crates).

A Java target is eligible if the shell, `env`, the JDK and the Unix tools of its script lie in the immutable Nix
store. As for every language, so must each directory of the search path, even if no tool comes from it. Its key
covers every staged path and byte, all these tools and the exact command. An edit of a test or of a file in a
[directory for tests](manifest.md#java-programs) leaves the archive as it is. Java has no cache for single classes,
so an edit compiles all sources of the target again.

A target in C or C++ is eligible if the shell, `env`, `ar`, `tar`, the compilers and SQLite lie in the
immutable Nix store. Its key covers every staged path and byte, all these tools and the exact command. An
edit of a test leaves the program as it is.

The Nix shell includes the drivers `sangulum-cc` and `sangulum-cxx` that invoke `ccache` with
the selected compiler. Its private `ccache/` directory holds up to 512 MiB
of C and C++ objects across workspaces, so an edit of one source compiles only that one again. Preprocessing runs before each lookup so
changes in included files affect the result. Without the drivers, commands start
the selected compiler directly. An unavailable private cache falls back to
the fork's temporary directory. Unverified toolchains get fresh builds and
temporary compiler state.

For C and C++, `cksum` selects one of 256 locks in the private `ccache/` directory
from the compiler, flags and source name. `flock` holds it for one compilation so
another command can find the object even on a cold request. A collision can delay
a compiler, but `ccache` still checks the preprocessed source. Linking and running
tests take no lock. Without either tool Build uses the compiler directly.

On the pinned Linux toolchain, `setpriv` installs Landlock read restrictions
before any command of a target with `native` or in C, C++, Java or Rust runs. The compiler and
tests can read the staged workspace, the Nix store, their private temporary and cache
directories, `/dev/null` and `/dev/urandom`. Blood can also read its own mount table. A test can read `/proc` as well,
for example to ask about its own process, and sees which other processes run on the host. A build cannot, because its
result could then depend on them.
The content of a header elsewhere on the host cannot reach a build. A kernel that
refuses the restriction makes the command fail, and without `setpriv` it does not start.

The restriction judges where a file really lies and only covers its content. A compiler still notices
whether a file of the host exists, and can read it if it is a link into the Nix store. If a source names an
absolute path or a macro in `#include`, or anything but a plain relative path in `__has_include` or
`__has_embed`, or if it uses `#embed`, its commands always run again and use no shared cache. The same holds for C
and Rust code that asks for the processor of the host with `-march=native`, `-mcpu=native`, `-mtune=native` or
`target-cpu=native`. Build searches the
text for the usual spellings and does not run the preprocessor, so this helps but is no guarantee. Declare
such files and include them by a relative path to get reuse back. Use trusted projects only. Other effects
such as writes and network access are not restricted.

The `index/` directory keeps a record of each build and drops the oldest ones if it has more than 4096 files. So a build
is also reused if you take an edit back, return to a branch or verify several worktrees with one state directory. A
matching record covers captured paths and bytes, dependency outputs, tools, arguments,
platform and the closed environment. Build reads and verifies the object
again before every hit. A missing or damaged entry causes a fresh build.
Objects in `objects/` share a 1 GiB limit. Least recently used entries can
be evicted between requests. Keep the entire state directory private.

### Compiled tests

Every test runs on each request, but this alone needs no compiler. Blood, Go and the
[compiled crates](#compiled-rust-crates) of Rust have caches for it. In C, C++ and Java each test is a program of its own,
so Build keeps these programs in `objects/` after all tests of a target have passed. The next request starts them from
there if the target is eligible and nothing in the key of the test has changed: the staged files with the tests, the outputs
it needs, the tools, the command, the platform and the environment. Otherwise the tests are compiled again, also if the
stored programs are gone or damaged. The report does not change, and warnings of the compiler only appear when it runs.
Build needs GNU `tar` to keep the programs. With another `tar`, each request compiles the tests again, while builds are still
reused.

A test may read `/proc` while it runs. Its compiler may not, as in a build, so the programs cannot depend on it. If the
path of the state directory has a line break, this restriction is missing for the compilers of tests in these languages, and
Build keeps no programs.

### Compiled Java rules

A small Java program of Sangulum Build calls the compiler and writes the archives. Java would compile it
again for each command, which takes longer than a small target. Build therefore keeps its classes in `java-cache/`,
with an entry for each combination of this program, the tools, the environment and the platform. Build compares an entry
with its hash before each use and replaces a damaged one. Nothing is kept if any tool could change or if the path of the
state directory has a colon. You can delete `java-cache/` whenever no request is running.

### Compiled Rust crates

Cargo compiles every dependency again when a project lies in another directory, and each command has a
directory of its own. Build therefore keeps the crates that `rustc` compiled in `rust-cache/`, across commands,
requests and projects. A build shares them with its tests. Tests always run, but unchanged test programs are not
compiled again, apart from the cases below.

| Edit | Compiled again |
| ---- | -------------- |
| Rust source of a package | Each package of the project whose directory holds the file |
| Rust source in the directory `tests` of a package, also a new one | The crates of each package around the file whose root source lies in its `tests`, usually the integration tests |
| Any other declared file, or another new or removed file, also in a vendored package | All packages of the project, because a macro can embed such a file |
| Content of a file in a vendored package | The package |

If a crate then has another compiled form, the crates that use it follow. A build script of a vendored package can name a
directory of its own where the compiler looks for libraries. Then an edit of any file there reaches all crates that Cargo
passes the directory to. A vendored package is one with a `.cargo-checksum.json`, as `cargo vendor` writes it.

For vendored packages in the Nix store, the cache key includes the package directory and its resolved store
path. This covers a vendor directory of symlinks such as Nix's `cargoDeps`. Both paths must be in the store.
Packages outside the project and the store are ineligible.

In a project with more than 3000 declared files outside of its vendored packages, an edit of any file compiles all
packages of the project again, and they share nothing between a build and a test with integration tests.

An entry belongs to everything that could change it: these files, the tools, the arguments, the environment, the files
that the build script of the package wrote and all crates below it. Build checks an entry by its hashes before each use
and replaces a damaged one. If the cache fails, Build compiles as without it. It only stops if it cannot remove what
an earlier attempt left.

Some crates are compiled every time, and so are the crates that use them:

- Code that asks for a path of the workspace, such as `env!("CARGO_MANIFEST_DIR")` or `env!("CARGO_BIN_EXE_app")`,
  because the next workspace has another one. This is common in tests. `OUT_DIR` is fine to include a generated source.
  The same holds for `env!` with a setting that belongs to one run, such as `HOME` or the number of threads.
- A crate that reads something else, such as a Rust source outside of its package, or whose macro writes a file that is
  not temporary. Build first runs the compiler without the right to do so. If it fails, it runs again with all rights of
  the command and its result is not kept. An error in your code can therefore start the compiler twice for this one
  crate.
- What Cargo compiles again in the same command for the tests of another package, for example because a build script
  names a missing file with `rerun-if-changed`.
- A crate with a macro that prints to the standard output, one whose build script leaves anything but files and
  directories in `OUT_DIR`, and one for which the compiler writes files that it does not report, as it can with
  `split-debuginfo` in the profile.
- A crate for which a build script names a library directory by a relative path, as in
  `cargo:rustc-link-search=native=lib`, or one outside of the project, the results of build scripts and the Nix store.
  Start the path with `CARGO_MANIFEST_DIR` instead. For a vendored package the directory also has to belong to one.
- What Cargo compiles while or after a build script changes files of the project instead of those in `OUT_DIR`. For a
  vendored package only changes in its own directory count.
- All crates if you use an older Cargo that writes them to one directory, if the state directory has unusual characters
  in its path, such as a space, if any tool could change or if `build.rs` names a file of the host.

The result is the same with and without the cache, apart from macros that do something unusual:

- One that goes on if it may not read or write a file gets none that does not belong to the crate and leaves none.
- One that lists the Nix store does not notice a new entry, and nor does a whole target.
- One that asks only for the size of such a file, or whether an integration test exists, can get an old answer, because
  this is no reading.
- One that depends on the time, the network or the path of the workspace, without a trace of the path in the result,
  goes unnoticed, as for whole targets. So does one that reads a setting of one run with `std::env::var`, such as
  `CARGO_BUILD_JOBS`. Only the compiler's own `env!` and `option_env!` say what they ask for.

A request that finds no entry has to store its crates and takes longer than one without the cache, 21 to 44 % in five
measurements with 62 small dependencies on a busy machine. If the entries need more than 2 GiB, Build removes the ones
that nobody used for the longest time until they need at most 1.5 GiB.

## Concurrent requests

Use the same private `SANGULUM_BUILD_HOME` on a local filesystem for all
requests that should share work. To set a common limit, give every client
the same budgets. Each build or test command takes one shared slot. Build
uses the smallest slot count allowed by these settings:

- `SANGULUM_BUILD_CPUS`: one slot per two CPUs, rounded down, with a minimum
  of one slot and a maximum of eight. By default Build uses the CPUs allowed
  to the process. Set this explicitly for a container with a CPU time quota.
- `SANGULUM_BUILD_MEMORY_MIB`: allow 512 MiB per command, including compiler
  threads. Build rounds down to whole slots and rejects less than 512 MiB.
- `SANGULUM_BUILD_IO_SLOTS`: allow one command per I/O slot, from one to eight.
  Leave this and the memory budget unset to use the CPU count alone.

For example, eight CPUs allow four commands. A memory budget of 1024 MiB
reduces that to two. With one I/O slot the clients run one command at a time.
The compiler thread setting still comes from the CPU count (four in this
example, at least two). These are scheduling estimates. Actual memory use,
CPU time and I/O throughput depend on the command. Use operating system
controls if you need hard limits.

Each client computes its own slot count. A client with two slots competes
for slots 0 and 1. Another with four can also use slots 2 and 3, even while
the first is waiting. Changing a budget leaves plans, fingerprints and
artifact bytes unchanged. Cache hits need no slot.

Independent actions of one request can use all slots. When a slot becomes free
the scheduler can start another ready action. Every action waits for all its
prerequisites to succeed. A failed action skips only its dependents. Commands
can finish in any order. The report and action diagnostics follow plan order and
artifacts remain sorted by path. A child process may briefly outlive a killed
request.

When requests compete for a slot, each has one place in the queue. Build groups
them by the resolved project directory, so two worktrees get separate turns.
When a command starts, later requests from its project move behind the other
waiting projects. Within a project the oldest eligible request goes first.
A request with more slots can take a higher slot without displacing
an earlier request that can only use lower slots.

With equal budgets, the first waiter of a new project waits for at most one
more admission per project ahead of it. This counts admissions after it joins
the queue. Running commands finish in their own time. The bound assumes
each waiter keeps polling and can renew its place within one second. A place
that stops renewing expires after one second. The queue lives in
`jobs/admission/queue.json` under a directory lock.

Waiting for an eligible build leaves the command slots available to other ready
actions. Each request runs its own tests, even when all builds are shared.

On a miss, one request reserves the build and checks the index again.
If another request supplied a matching result in the meantime, the waiting
request verifies the bytes and reports `joined`. An immediate hit is
`reused`. A miss after waiting still requires a build. This can happen if
the producer stopped, storage failed or the object was evicted.

The private `jobs/` directory holds up to 8 command locks and 256 build
locks. A fingerprint prefix selects the lock. Unrelated builds can briefly
queue behind each other, but sharing requires a full fingerprint match.
The operating system releases locks on process exit. Leave the directories
in place while any request is running.

The [terminal display](cli.md#terminal-progress) counts both `reused` and
`joined` as hits while actions are running. It separates them in the summary.
An action's elapsed time runs from launch until the scheduler collects its
result. Total elapsed time includes planning, waiting and cleanup.

### Subscriber recovery

Each [tracked verification](cli.md#control-a-verification) holds its own
directory lock in `jobs/subscribers/JOB_ID`. The ID is derived from the
resolved project path and the private subscription. Build stores the state
there and keeps the subscription out of commands, reports and cache keys.
This assumes trusted projects and a private state directory. Processes
running as the same user can access that user's files.

Cancellation and completion take turns under the parent directory lock.
The first one recorded wins. The coordinator checks for cancellation while
waiting for locks and polling commands. Preparation and cleanup can delay
the response. If the coordinator dies before recording a terminal state,
its lock disappears and a later query reports `interrupted`.

Cancelling a waiter leaves the producer running. If the producer exits,
one waiter takes the build lock, checks the index and verifies the object
again. It can use an already published result or rebuild a missing object
from its own inputs. Other waiters can then join. Each caller still needs
fresh tests. A job state alone never authorizes reuse.

Build keeps one small directory per tracked request so that later queries
and duplicate submissions remain unambiguous. There is no automatic expiry.
Keep the records until all callers have finished and no longer need them.
Removing a record also removes duplicate protection for that subscription.

## Measuring incremental work

One local Linux run used the pinned shell, a release CLI and a separate
state directory for each project. Every measurement started a new CLI
process. Times include test execution. The measurements are illustrative and depend on the machine.

| Target | Cold | Unchanged | After edit | Commands, cold / warm / edited | Build hits, cold / warm / edited |
| --- | ---: | ---: | ---: | --- | --- |
| Diamond `compiler` | 5.85 s | 2.72 s | 5.31 s | 6 / 3 / 5 | 0 / 3 / 1 |
| Go `hello` | 8.44 s | 0.26 s | 0.25 s | 2 / 1 / 1 | 0 / 1 / 1 |
| Go `hello` with SQLite | 8.96 s | 0.74 s | 2.21 s | 2 / 1 / 1 | 0 / 1 / 1 |

Use a disposable copy of each fixture in a Git repository with a commit.
Run `sangulum verify TARGET --project DIR --stats --json` twice, edit the copy
and repeat using the same state directory. For Diamond replace `Builds` by
`Parses` in the first comment of `src/parser.blood`. For both Go examples
append a comment to `main_test.go`. Compare the edited artifacts and fresh
test counters with a fourth request using a new state directory.

In this sample validation, state reading and expansion took 0.15–0.51 ms
per request. Small projects can spend longer reading a snapshot than
sorting from scratch. Use the separate timers and action counts to
distinguish that cost from compiler and test time.

## Local Ichnora benchmark

Pass a trusted local Ichnora checkout with its Go dependencies already
available in the local module cache. Run from the Sangulum Build checkout
after `just build` in the development shell.

```sh
python3 -B tools/benchmark_ichnora.py /path/to/ichnora --check-ccache
```

The benchmark copies sources from the local commit into a temporary project,
vendors offline, builds `./cmd/ichnora` and runs the real `internal/store`
tests with temporary databases. It leaves the checkout and live service
alone. Each timed JSON record covers one `verify` request, including tests
and output publication. Setup and the independent digest check run outside
the timer. The benchmark checks a cold build, a warm hit, a test-only edit,
an embedded SQL edit and a rebuild after removing the temporary cached
executable. Every run checks the executable digest, invalidated action IDs and fresh
test counts. The JSON lines also carry the planning and execution statistics.

The optional `--check-ccache` repeats the rebuild with an empty Go cache.
It requires the same executable bytes and reports how many C objects
`ccache` served during this last request.
