# Manifest

A project describes its targets in `BUILD.sangulum` in its root directory. A
target is a result that you can ask for by name, as in [`plan parser`](cli.md#plan).
[Sangulum Build CLI](cli.md) describes the commands and [reuse](reuse.md) what they keep between requests.

The [diamond fixture](../fixtures/diamond) is a small Blood project with four
targets. This is its manifest without `formatter` and `compiler`, which look like
`parser`:

```text
target core {
    rule "blood-program"
    entry "diamond.core.main"
    inputs ["package.blood", "package.lock", test "src/core.blood"]
    outputs ["build/core"]
    needs []
}

target parser {
    rule "blood-program"
    entry "diamond.parser.main"
    inputs ["package.blood", "package.lock", test "src/parser.blood"]
    outputs ["build/parser"]
    needs [core]
}
```

A file holds one or more targets. Each field can appear at most once.

| Field     | Value |
| --------- | ----- |
| `rule`    | A [language](#languages), `blood`, `c`, `cpp`, `go`, `java` or `rust`, followed by `-program`, `-library` or `-test`. [Nix flakes](#nix-flakes) use `nix-build` and `nix-check`. |
| `profile` | Optional `dev` or `release` for a [build](#profile) with an output, except in Go, Java and Nix. |
| `native`  | Optional. What the target uses from C, `c` and `sqlite3`. See [native code](#native-code). |
| `entry`   | A Blood main function, the C or C++ source with `main`, a local Go package, a Java main class source, a Rust crate root or a Nix flake attribute. Both Nix rules require it. Other standalone tests omit it, as do libraries outside Go and Rust. |
| `inputs`  | The target's own files, including package files. [`test`](#tests-and-file-lists) stands before a file whose tests the target runs. |
| `outputs` | One executable for a program, one archive for a library, which only Go requires. A Rust library can also be a shared one. Omit or use `[]` for tests and Nix rules. |
| `needs`   | Direct dependencies, possibly `[]`. |

The order of targets, fields and list entries has no meaning. No list may name the
same entry twice. Beside the targets the file can hold one list of
[excluded files](#excluded-files).

The manifest of [Sangulum Build itself](../BUILD.sangulum) is a larger example.

## Tests and file lists

An entry of `inputs` is one of these:

| Entry | Meaning |
| ----- | ------- |
| `"src/queue.blood"` | A file that the commands of the target can read. |
| `test "src/queue_tests.blood"` | The same, and the target runs its tests. Rules ending in `-program` or `-test` require at least one. [Nix](#nix-flakes) uses this marker for package rebuilds. |
| `list "src/queue.files"` | Every file that this list names. |

A list is a file of its own, whose name ends with `.files`. It keeps the names of the sources
beside the sources, so that a change in one directory touches neither the manifest nor the list of
another directory. A list for a large target can look like this:

```text
// src/store/store.files
source "store.blood"
test "store_tests.blood"
// Prepared answers for the tests.
source "testdata/answers.json"
```

- Each entry has the word `source` or `test` before a path. **The path starts at the directory of
  the list.** It must stay below it, so `../` is an error.
- `source` before a file that looks like a test says that no test of this file runs. Go runs
  every `*_test.go` file of a package and needs `test` there.
- The word `list` works only in the manifest, so a list never includes another one. It can declare such a
  file with `source` as plain data. There are no patterns. A list without an entry is an error.
- Line breaks have no meaning, as in the manifest. `sangulum lang fmt` puts each entry on a line of its own.
- Several targets can name the same list. All targets together can have 250,000 inputs, whose
  paths have at most 64 MiB. One target gets every file once: a file or list that it names twice
  is an error, whose message has both places.
- A list belongs to the manifest. The commands do not see it, unless it is an input as well. It
  must exist and must not be a link. It cannot be an output or be excluded.

`plan` gives the same actions whether a file stands in the manifest or in a list. The field
`manifests` of `plan --json` names the manifest and all lists that were read for them.

## Inputs and dependencies

`inputs` lists only what the target owns. Files of another target are reached by
naming that target in `needs`. The rule selects each action's files from
the target's inputs and those of all its dependencies. A dependency can
use another language. Its build and tests must succeed before the dependent
build starts. The workspace receives source files only. Linking a program
against another target's output is outside this contract.

Independent actions can wait for [other projects](reuse.md#concurrent-requests)
to finish a command. CPU, memory and I/O budgets apply to build and test
commands across projects. Set them in the caller's environment. They leave
the target declarations, dependencies and plan unchanged.
An [agent subscription](cli.md#control-a-verification) belongs to one
verification request. It never appears in a target or its command.
[Terminal progress](cli.md#terminal-progress) counts each planned build
and test action once. One test action can run many individual tests.

In the Blood example, `compiler` depends on `parser` and `parser` on `core`,
so `compiler` reads these files:

```text
package.blood  package.lock  src/compiler.blood  src/core.blood  src/parser.blood
```

`src/formatter.blood` is not among them, so in the workspace of `verify` an edit of it cannot affect `compiler`.
In a full checkout it can, because Blood [loads every file](#blood-programs) of a package.

Declare every file that a command reads. Nothing is added for you, and there are no
patterns such as `src/*.blood`. Build reports a [forgotten source](#excluded-files), but
no other undeclared file.

## Excluded files

A command never sees an undeclared file. A forgotten test would simply not run, and
everything else could still succeed. `plan` and `verify` therefore compare the project
directory with the manifest and fail with `undeclared_source` if no target declares a
source file that counts by the rules below:

```text
BUILD.sangulum: declare these sources or list them in `excluded`, no command sees them: `broken_test.go` (add as `test` to `inputs` of `hello`)
```

The hint names every target that owns a source in the same directory, or
else the rule of the targets that can take the file. If a list lies in that directory or above it,
the hint has the line for the nearest one. A name like `*_test.go` or
`*_tests.blood` counts as a test. It is a guess that you should check. If no target can
declare the file as it is, such as a link, the hint says what to do first. The message
names at most 20 files. A Blood test that is in `inputs` without the word `test` does
not run and is not reported.

If no target should use a file, name it in `excluded` and say why. The list stands
outside of the targets, at most once:

```text
// Starts a database, so it runs by hand.
excluded ["store_manual_test.go", "tools"]
```

- An entry is a file or a directory with everything below it, including files that are
  added later. It must not be an input, lie below one or hold one. It need not exist,
  so that it can name generated files.
- Nix rules check `.nix` files and `flake.lock`. List scripts, templates and other data read by the flake as inputs too.
- Blood rules check `.blood` files, Go rules `.go` files, Java rules `.java` files and Rust rules `.rs` files. Except in Rust, targets with
  [`native ["c"]`](#native-code) also check what Go's build package hands to a C compiler:
  C (`.c`, `.h`), C++ (`.cc`, `.cpp`, `.cxx`, `.hh`, `.hpp`, `.hxx`), Objective-C (`.m`), Fortran
  (`.f`, `.F`, `.for`, `.f90`) and assembly (`.s`, `.S`, `.sx`). Only Go then checks `.syso`,
  `.swig` and `.swigcxx` files too.
  The search includes files that Git ignores. Declare linked libraries and embedded
  data explicitly, as the search cannot infer them from their names.
- Hidden directories are skipped. For Go this also holds for names that start with `.`
  or `_` and for directories called `testdata` or `vendor`, for Rust for directories called
  `target` or `vendor`, and for Java for directories called `target` or `build` that do not lie below `src`.
- A directory with its own `BUILD.sangulum` is another project and is skipped. One with
  its own `go.mod` or `package.blood` is skipped for that language, even if a target
  declares files in it. A `Cargo.toml` ends no search, because its package could be a forgotten
  member of the workspace. List packages that are no members in `excluded`.
- In a [Blood workspace](#blood-workspaces), which is a project with a target that declares
  `workspace.blood`, neither a `package.blood` nor a `BUILD.sangulum` ends the search for
  Blood sources, because it could belong to a forgotten member. List packages and projects
  that are no members in `excluded`. As everywhere, Blood sources only count if the
  manifest has a Blood target.
- Links to directories are not followed. A linked source file counts. The search assumes
  that nobody replaces a directory while it runs.
- A directory that cannot be read is an error too, unless it is excluded. So is any
  name in a searched directory that is not valid UTF-8, because no manifest can spell it.
  Only names that the tools skip may be like that.

`affected` and `explain` only read the manifest. They report an excluded path as
[undeclared](cli.md#undeclared-paths).

## Names and paths

A target name has 1 to 64 ASCII letters, digits, `.`, `_` or `-` and starts with a
letter or digit.

Paths in the manifest are relative to the project directory, those in a
[file list](#tests-and-file-lists) to the directory of the list. They separate directories with `/`.
Absolute paths, `.` and `..`, empty parts as in `src//core.blood` or `src/`,
backslashes, control characters and a leading `-` are errors. In C and C++ targets, sources and
outputs cannot start with `@` either, because the compiler reads its options from such a file. The
path of a Rust source or a `Cargo.toml` cannot contain a double quote.

An output must not be the manifest, one of its lists or an input of any target. It also must not lie
below one of them, nor be a directory that holds one. Whole names count: `build/a`
and `build/ab` do not conflict.

## Files and links

`BUILD.sangulum`, its lists and every input must be regular files that can be opened for
reading. A missing or unreadable file, a directory and a special file such as a
device or a FIFO are mistakes. Build opens each input only to see that it can be
read and does not wait for it.

The manifest must not be a symbolic link, wherever the link leads. Neither may a list, an
input or a directory on its path below the project directory, because a link would
hide which file is really read. Build reports the link and does not look at its
destination. The project directory itself may be a link or be reached through links.

## Syntax

- `rule`, `profile` and `entry` take a string, `needs` a list of bare target names and the other
  fields and `excluded` a list of strings. Only in `inputs` a string can have a word before it. A
  string follows the rules of JSON.
- Entries of a list are separated by commas. A comma may follow the last one.
- A comment starts with `//` and has a line of its own. It stands above a target, a
  field, `excluded`, an entry or a closing bracket. A comment behind code is an error,
  so it is always clear what a comment describes.
- White space has no meaning. There are no variables, conditions, patterns or commands.
- An entry of a file list ends without a comma. Comments work as in the manifest.

`sangulum lang fmt` reads a manifest or a file list on stdin and prints it in the standard layout. It
keeps every comment and the order of targets and entries, see the
[language guide](language/README.md).

## Errors

The manifest is checked as a whole. One mistake in any target fails the request
with the code `invalid_manifest`, even if it asks for another target. The message
describes the first mistake found. A manifest that has more than 1 MiB together with its lists
is a mistake too. A mistake in the text starts with its file, line and column, the last two
counted from 1 in characters. Then follow the target, the field and the value. These are the messages
for a missing comma, a misspelled field, an absolute path, an output over a source, an
absent file, an absent list and a mistake in a list:

```text
BUILD.sangulum:12:29: target `parser`, field `inputs`: expected `,` or `]`, found `"`
BUILD.sangulum:12:5: target `parser`: unknown field `input`, allowed are rule, profile, native, entry, inputs, outputs, needs
BUILD.sangulum:12:51: target `parser`, field `inputs`: path `/src/parser.blood` is absolute, write it relative to the project
BUILD.sangulum:13:14: target `parser`, field `outputs`: `src/core.blood` overlaps the input `src/core.blood` of target `core`
BUILD.sangulum:12:51: target `parser`, field `inputs`: `src/parsr.blood` does not exist
BUILD.sangulum:12:29: target `parser`, field `inputs`: the list `src/parser.files` does not exist
src/parser.files:2:1: expected `source` or `test`, found `"`
```

A dependency on a target that does not exist, dependencies in a circle and
colliding outputs have [codes of their own](cli.md#errors-of-a-plan).

## Rules

A rule turns a target into fixed commands. The manifest cannot contain commands of its own. [`plan`](cli.md#plan)
lists the commands. [`verify`](cli.md#verify) runs each in a separate workspace with its declared inputs and
checks the test report.

A rule ending with `-program` builds one executable and runs the tests of the target, at least one. One ending with
`-library` checks or archives sources for other targets, and one ending with `-test` only runs tests. The
rest depends on the [language](#languages).

## Nix flakes

The [flake example](../examples/flake) builds a package and checks its contents.

```sangulum
target greeting {
    rule "nix-check"
    entry "checks.x86_64-linux.greeting"
    inputs [list "flake.files"]
    needs [message]
}

target message {
    rule "nix-build"
    entry "packages.x86_64-linux.default"
    inputs [list "flake.files", "message.txt"]
    needs []
}
```

Both targets declare the root `flake.nix` and `flake.lock` through [one list](../examples/flake/flake.files).
The check also receives `message.txt` from its dependency. A check used as a dependency passes on
its verdict and keeps its inputs private.

```console
$ sangulum plan greeting --project examples/flake
message:build
greeting:build
greeting:test
```

- `nix-build` takes `packages.SYSTEM.NAME`. Change `source "flake.nix"` to `test "flake.nix"`
  in the list to request a reproducibility test of the package as well. A package without
  that marker has no direct test for [agent requests](cli.md#agent).
- `nix-check` takes `checks.SYSTEM.NAME` and always runs the reproducibility test.
- For both rules, each part follows the [target name](#names-and-paths) rules, without dots.
  Only the staged local flake can be selected. Specify other inputs as sources.
- The staged flake has no Git metadata. Its `lastModified` is fixed at 1, the Nix store
  timestamp, so a new staging directory cannot change the derivation between actions.
- Leave out `native`, `profile` and `outputs`. Nix owns the tools and store paths.
  Verification runs `nix build` with `--no-link`, disabled lock updates and no registry lookup.
  Provision the locked inputs and build dependencies first. The command uses `--offline`,
  which disables substituters. It does not isolate a project from the network.
- A test runs `nix build --rebuild` after the build succeeds. Nix compares the freshly built
  output with the store result. Keep timestamps and run-specific logs out of check outputs.
  The [report](cli.md#verify-json) counts one derivation comparison. It cannot count tests
  inside a derivation or guarantee that its dependencies ran again.

## Languages

The compiler rules share the graph, source checks and reports with [Nix](#nix-flakes).
Their inputs and test selections differ as follows.

| | Blood | C and C++ | Go | Java | Rust |
| --- | --- | --- | --- | --- | --- |
| Files that every target declares | `package.blood` and `package.lock`, or `workspace.blood` | None | `go.mod` | None | `Cargo.toml` and `Cargo.lock` |
| `entry` of a program | A function such as `app.main` | A source such as `src/main.c` | A package such as `./cmd/app` | A source such as `src/app/Main.java` | A source such as `src/main.rs` |
| One test | A `test` block | A source with its own `main` | A `Test` function or subtest | A source with its own `main` | A `#[test]` function |
| Library without an output | Checks the sources | Compiles the sources | Not available | Compiles the sources | Checks the sources |
| `profile` | `dev` and `release` | `dev` and `release` | Not available | Not available | `dev` and `release` |
| Several packages per project | [Workspaces](#blood-workspaces) | Any number of libraries | Packages of one module | Any number of libraries | Cargo workspaces |
| C sources | `native ["c"]` | Always | `native ["c"]` | Not available | Always, through a build script |
| SQLite | Not available | `native ["sqlite3"]` | `native ["c", "sqlite3"]` | Not available | `native ["sqlite3"]` |
| [Reuse](reuse.md#build-reuse) of builds | Single packages, also with C | Yes | Yes, also with C | Yes | Yes |
| Unchanged tests start without a compiler | From Blood's object cache, without C | [Yes](reuse.md#compiled-tests) | From Go's cache | [Yes](reuse.md#compiled-tests) | From the compiled crates |
| Compiler cache across requests | Blood's object cache, without C | `ccache` | Go's cache, and `ccache` for C | None | [Compiled crates](reuse.md#compiled-rust-crates), and `ccache` for C |

## Libraries and standalone tests

The [mixed example](../fixtures/libraries/BUILD.sangulum) has two programs that
share a Blood library and a separate test target for a Go package.

```sangulum
target calc {
    rule "go-library"
    entry "./calc"
    inputs ["go.mod", "calc/calc.go"]
    outputs ["build/calc.a"]
    needs []
}

target calc-tests {
    rule "go-test"
    inputs ["go.mod", test "calc/calc_test.go"]
    needs [calc]
}
```

```sh
sangulum plan suite --project fixtures/libraries
sangulum verify calc-tests --project fixtures/libraries --json
```

- A `blood-library` without an output runs `blood --frozen check` once per request for all
  consumers, or not at all if Build can [reuse the last check](reuse.md#build-reuse). For a static archive, declare one
  output, export symbols with `@export` and grant them in `package.blood`.
  Build uses `blood --frozen build --dev --emit staticlib -o PATH`.
- `go-library` selects a local, non-main package with
  `entry` and builds an archive using `-buildmode=archive`.
- `c-library` and `cpp-library` compile their sources and write an archive
  if they declare an output.
- `java-library` compiles its sources and packs them with its resources if it declares an output.
- `rust-library` runs `cargo check` for the crate in `entry` without an output. Otherwise the ending
  of the output, `.rlib`, `.a` or `.so`, selects a file that Cargo builds for it.
- The rules ending with `-test` run just a test action. Each
  declares its package or module files and the selected test sources.
  A test reads the sources of its ordinary dependencies. Depending on
  a standalone test waits for its verdict without importing its private files.
  All selected tests run afresh, including tests attached to a library.

Consumers compile the declared sources with their own tools. The archive is
a separately usable result. Build does not inject it into a linker command.

## Profile

Programs and archives in Blood, C, C++ and Rust accept profiles. `profile "release"` replaces `--dev` with `--release`
in the build command of Blood and `-O1` with `-O2 -DNDEBUG` in the one of C and C++. In Rust it adds `--release`, which
selects the profile of this name in `Cargo.toml`. The test command stays
the same. Blood on its own builds for release without either option, so `plan` always names one. The profile is
part of the command, and a build of one profile is never reused for the other.

## Native code

`native` lists what a target uses from C. It works with programs, libraries and tests.
Everything else about the rule of the language still applies.

| Entry | Effect |
| --- | --- |
| `c` | The target may compile C. Undeclared C sources and headers are reported. Its outputs may not be named like the C files below. |
| `sqlite3` | Also links the SQLite library of the system. It needs `c`. |

Java targets cannot use the field. Targets in C, C++ and Rust always work as with `c` and do not list it. Rust needs a C compiler to link.

If all tools and libraries lie on immutable Nix store paths, the compiler and the tests of
such a target cannot [read other files of the host](reuse.md#build-reuse). With any other path
their reads are not restricted, and no build is reused.

In Blood and Go the endings of C files are `.c`, `.cc`, `.cpp`, `.cxx`, `.m`, `.h`, `.hh`,
`.hpp`, `.hxx`, `.f`, `.F`, `.for`, `.f90`, `.s`, `.S` and `.sx`. A target in C knows `.c` and `.h`, one in
C++ also `.cc`, `.cpp`, `.cxx`, `.hh`, `.hpp` and `.hxx`. A file with one of these endings that
no target declares is reported. Rust targets do not look for them. No part of an output path of any target with C may
have one of the endings of the first list, `.syso`, `.swig`, `.swigcxx`, `.gch`, `.pch`, `.o`, `.a`, `.so` or a
version of it such as `.so.1.2`. Only the archive of a library ends with `.a` and only a Rust library with `.so`. The list is
closed. Build does not look for other files that C code includes.

A Blood package names its C sources in the `ffi` field of `package.blood`. The compiler is
the one in `BLOOD_CC`. Blood also compiles them without the entry `c`, but then forgotten
C files are not reported and reads are not restricted.
Blood does not record where a system library lies. Its programs would not find SQLite, so
the rule refuses `sqlite3`.

Go compiles the C sources beside its own files and those that they include. The
[example](../examples/hello-sqlite/BUILD.sangulum) declares the header
and the file read by `//go:embed` alongside its Go sources.

```text
target hello {
    rule "go-program"
    native ["c", "sqlite3"]
    entry "."
    inputs ["go.mod", "include/name.h", "main.go", test "main_test.go", "message.txt"]
    outputs ["build/hello"]
    needs []
}
```

Execution sets `CGO_ENABLED=1` and uses the compiler in `SANGULUM_CC`. With `sqlite3`
both planned commands include `-tags=libsqlite3`, and execution supplies the SQLite
include directory, library directory, runtime search path and `-lsqlite3`.
The development shell uses Clang. A compatible GCC driver can also be
selected with `export SANGULUM_CC="$(command -v gcc)"` when GCC is
available. Ambient `CC`, `CGO_*`, `NIX_LDFLAGS` and
`GOFLAGS` are ignored. Keep project-specific C and linker directives in
declared sources. Declare all native sources, included headers, archives,
embedded resources and vendored files that the build or tests read.

## Blood programs

The [Blood example](../examples/hello-blood) declares a single program. The target `parser` at the top of this page
has these commands:

```sh
blood --frozen build diamond.parser.main --dev -o build/parser
blood --frozen test src/parser.blood
```

`verify` checks the [test tools](cli.md#verify) before starting a workspace
and adds `--json` to the test command to check its report.

- `entry` is the function to run, with its namespace.
- Write `test` before every `.blood` source whose `test` blocks the target runs. A program needs at least
  one. Package and workspace declarations cannot serve as tests.
- Every target lists `package.blood` and `package.lock` of the project directory, because every Blood command reads
  them. Blood needs the first one. It also runs without the second one, but reads it as soon as it exists and
  fails if it is malformed. A lock that is not listed would change results unnoticed. A project without
  packages has the lock `Lock { deps: [] }`. A [workspace](#blood-workspaces) has other rules.
- Blood loads every file of a package. In a full checkout, a syntax error in a file that the target does not
  reach breaks its build and its tests as well. The workspace of `verify` only has the files that the action [selects](#inputs-and-dependencies),
  the ones of its dependencies included.

## Blood workspaces

A project with several Blood packages declares its `workspace.blood` instead of
`package.blood` and `package.lock` in the project directory. The
[workspace fixture](../fixtures/workspace) has a program, a library and a binding to C:

```text
target initials {
    rule "blood-program"
    profile "release"
    entry "app.main"
    inputs [
        "workspace.blood",
        "app/package.blood",
        "app/src/main.blood",
        "letters/package.blood",
        "letters/src/letters.blood",
        "words/package.blood",
        "words/src/words.blood",
        test "words/src/words_tests.blood",
    ]
    outputs ["build/initials"]
    needs []
}
```

- Declare the files of **every** member, also of those that the program does not use. Blood
  loads the whole workspace for each command and refuses it if a member is missing or
  has no sources. This applies to library and test targets too.
- `test` stands before files, not packages. `blood test words` in a checkout corresponds to all
  test files of `words`. They can come from several members.
- Declare the `package.lock` beside `workspace.blood` if there is one. Blood reads it as soon
  as it exists. The lock of a member has no effect.
- `ffi` and `allow_ffi` work as in any Blood build. Declare every C source, header and
  library in the project that a member names. With [`native ["c"]`](#native-code) the search
  finds forgotten C sources and headers.
- If any target declares `workspace.blood`, all Blood targets must.
- `verify` builds a workspace afresh every time. The [reuse](reuse.md#build-reuse) of builds does
  not cover it.

A member can lie in a Git submodule. Build reads its files from the working tree like all
others, including edits that nobody committed. It does not compare them with the commit that
the project pins. Without `git submodule update --init` the inputs do not exist and `plan`
says so. An update that adds or removes a source is refused until the manifest follows.

## C and C++ programs

The [C example](../examples/hello-c) has a library and a program that uses it. The
[C++ example](../examples/hello-cpp) is a single program.

```sangulum
target greeting {
    rule "c-library"
    inputs ["include/greeting.h", "src/greeting.c"]
    needs []
}

target hello {
    rule "c-program"
    entry "src/main.c"
    inputs [test "src/greeting_test.c", "src/main.c"]
    outputs ["build/hello"]
    needs [greeting]
}
```

- Programs and tests are compiled from the sources of the target and of the C and C++
  libraries in `needs`, also of those that these libraries need. A library compiles only its
  own sources. With `outputs` it puts them into an archive, otherwise it only checks them.
- Programs and tests in `needs` only have to succeed. A `cpp-*` target can contain and use C.
  A `c-*` target cannot link a `cpp-library`.
- `entry` is the source with `main`. The tests of the target leave it out.
- Each source marked `test` becomes a program of its own with a `main`, linked with all
  other sources. The test passes if it ends with status 0. It starts in the
  project directory. What it prints goes to the diagnostics.
- `#include` finds headers beside the source, below the project directory and below every
  directory called `include` that holds an input of the target or its libraries. Declare
  every header. A target that needs only headers lists them itself, for example through a
  shared [file list](#tests-and-file-lists).
- C is compiled as C17 and C++ as C++20, with `-O1` or in a [release](#profile) with
  `-O2 -DNDEBUG`. Programs link the math library and, with `native ["sqlite3"]`, SQLite.
  There are no other options.

A plan names the commands of both languages `sangulum-c`, followed by the rule, what to do, the
output, the options, the sources and the tests.

```sh
sangulum-c c-program program build/hello -O1 -I. -Iinclude -- src/greeting.c src/main.c --
sangulum-c c-program test '' -O1 -I. -Iinclude -- src/greeting.c -- src/greeting_test.c
```

The name stands for a [fixed shell script](../src/rules/c.blood) that `verify` passes to `sh`. It compiles
the sources side by side. If one of them fails, it still compiles the others, prints all errors and
stops. Otherwise it links and runs the tests one after the other. The compilers are the ones in
`SANGULUM_CC` and `SANGULUM_CXX`. Clang and GCC work.
The rules for [native code](#native-code) apply to C and C++ as well.

## Go programs

The [Go example](../examples/hello-go) declares a single main package.

```text
target hello {
    rule "go-program"
    entry "."
    inputs ["go.mod", "main.go", test "main_test.go"]
    outputs ["build/hello"]
    needs []
}
```

```sh
go build -mod=vendor -trimpath -buildvcs=false -buildmode=exe -o build/hello .
go test -mod=vendor -trimpath -buildvcs=false -count=1 -json .
```

- Put `go.mod` in the project root and include it in each Go target.
  Use `.` or a literal local package such as `./cmd/server` for `entry`.
  Include a non-test Go source in that directory. Package patterns,
  import paths and individual files cannot serve as the entry point.
- List the files of local packages, embedded data and any vendored sources
  the commands need. Include `go.sum` and `vendor/modules.txt` when used.
  The rule uses the local SDK with workspace discovery and module downloads
  disabled, and without C unless the target declares [`native`](#native-code).
  It cannot fetch missing dependencies.
- Keep headers inside the project and declare them as inputs. A host path in
  `#cgo` flags [prevents reuse](reuse.md#build-reuse).
- List every owned `*_test.go` file with the word `test`. The build
  omits these files. The test action includes the selected target's test
  files and runs their package directories once each, sorted by path. Keep
  embedded resources separate from test sources.
- Go selects runnable tests according to its build constraints. The
  [test command](https://pkg.go.dev/cmd/go#hdr-Test_packages) disables
  verdict caching with `-count=1`. Build checks the
  [JSON events](https://pkg.go.dev/cmd/test2json) for complete, dated
  runs and verdicts, including subtests. At least one test must run per
  selected package. Skips, cached results and missing verdicts cannot prove
  success. The counts describe named runs, including subtests.

## Java programs

The [Java example](../examples/hello-java) is a program with a resource and a test:

```sangulum
target hello {
    rule "java-program"
    entry "src/app/Main.java"
    inputs [
        "src/app/Greeting.java",
        "src/app/Main.java",
        "src/resources/app/greeting.txt",
        test "test/app/GreetingTest.java",
    ]
    outputs ["build/hello.jar"]
    needs []
}
```

- `entry` is the source of the class with `main`. The output is an archive that `java -jar` starts, so its name ends
  with `.jar`. It holds everything that the program needs apart from Java itself, also the content of all libraries.
- Programs and tests are compiled from the sources of the target and of the Java libraries in `needs`, also of those
  that these libraries need. So are libraries, but with `outputs` a library puts only its own classes and resources
  into the `.jar` file. Without it, it only checks the sources. A library has at least one source of its own that is
  not for tests.
- Each source marked `test` has a `main` of its own, which runs in the project directory with `assert` turned on. The
  test passes if Java ends with status 0. An exception that leaves `main` fails it, but one that only ends another
  thread does not, so a test has to pass such a failure on. What it prints goes to the diagnostics. Tests need a
  [state directory](cli.md#verify) without `:` in its path, because Java would split the path there.
- A file below a directory `test` or `tests` belongs to the tests alone. The program and other targets do not get it,
  and an edit of it builds nothing again. What follows after a directory `main` or `java` is a package, whose name can
  be `test` as well.
- A target cannot mark a file as `test` that is a source of a library which it needs. `plan` names both of them.
- A resource is a declared file below a directory `resources`, and the rest of its path is its name for
  `getResource`. Files ending with `.java` or `.jar` are sources and archives there as well.
- The resources of the tests stand before the program on the class path, so one of them can replace a resource of the
  program with the same name. It cannot replace a class of the program or lie below a directory with the name of one.
  A name of one test resource cannot be the directory of another one.
- Nothing is downloaded. Copy the archives that the target uses into the project and list the `.jar` files. Those of a
  library reach every target that needs it.
- Classes and resources from different places, such as two archives or a library and the target, can only have the same
  name if they have the same content. The same goes for the resources of the tests among themselves. If one archive has
  several files with the same name, the one that Java finds counts.
- Files directly in `META-INF/services` are joined. Of other files in `META-INF` that are no classes the first one stays,
  and the manifests, signatures and module descriptions of archives are left out. So the `Class-Path` of an archive has
  no effect, not even for the compiler or a test. Of an archive with `Multi-Release: true`, the output has the files for
  the version of the tools.
- Sources are UTF-8 and compiled for the Java version of the tools, which is 17 or later, with debug information and
  without annotation processors. There are no other options and no [profiles](#profile). Everything is on the class
  path. Name a `module-info.java` in [`excluded`](#excluded-files).
- The class of `entry` and of a test has the name of its file and a `main` of its own that Java starts. An inherited one
  does not count. With Java 25 or later it can also be one that is not `static` or has no parameter. An `Application` of
  JavaFX needs a JDK that includes JavaFX.
- One `META-INF/MANIFEST.MF` among the resources of the target is where the manifest of its archive starts from. Two that
  differ are refused. `Main-Class` always names the class of `entry`, and `Multi-Release` is left out.

A test framework that a program can start needs no support of its own. List its archives and a test whose `main` starts it
and ends with its status. Build then counts this one test.

A plan names the commands `sangulum-java`, followed by the rule, what to do, the output and the source of the main
class. Then follow the sources of the target, those of its libraries, the resources of the target, those of its
libraries, archives, resources for tests and tests.

```sh
sangulum-java java-program program build/hello.jar src/app/Main.java -- src/app/Greeting.java src/app/Main.java -- -- src/resources/app/greeting.txt -- -- -- --
sangulum-java java-program test '' src/app/Main.java -- src/app/Greeting.java src/app/Main.java -- -- src/resources/app/greeting.txt -- -- -- -- test/app/GreetingTest.java
```

The name stands for a [fixed script](../src/rules/java_script.blood) that `verify` passes to `sh`. It starts a program
in Java, which calls the compiler of the JDK. Every file in an archive has the same date, so equal inputs give equal
bytes. The compiler and the tests cannot [read other files of the host](reuse.md#build-reuse) if all tools lie in the
Nix store.

## Rust programs

The [Rust example](../examples/hello-rust) is a package without dependencies. The
[workspace fixture](../fixtures/crates) has two packages of its own and a vendored one:

```text
target hello {
    rule "rust-program"
    profile "release"
    entry "app/src/main.rs"
    inputs [list "cargo.files", test "app/src/main.rs", test "app/tests/output.rs"]
    outputs ["build/hello"]
    needs [score]
}
```

- `entry` is the root source of a crate that Cargo builds, such as `src/main.rs`, `src/bin/tool.rs`,
  `examples/demo.rs` or `src/lib.rs`. Build looks for the crate in the workspace of the nearest `Cargo.toml` above
  this file. Each crate there needs a root source of its own.
- `test` stands before root sources too. `test "src/lib.rs"` runs all unit tests of this library and
  `test "tests/output.rs"` the integration tests in this file. Do not mark other modules. All tests of the
  crate have to run, so one with `#[ignore]` and a crate without tests fail with `tests_unproved`. So does a
  test that ends the whole program. A crate with `harness = false` fails, because nothing tells which tests it
  has. Documentation tests do not run.
- List `Cargo.lock`, the `Cargo.toml` beside it and the one of **every** workspace member, because Cargo reads them
  for each command. Cargo also looks for the sources of each crate. If a member names their paths in `Cargo.toml`, as
  the fixture does with `[lib]` and `[[bin]]`, only the targets that build a crate need them. A
  shared [file list](#tests-and-file-lists) keeps such files in one place.
- Nothing is downloaded. `cargo vendor` copies all packages of the lock into the project and prints
  settings for `.cargo/config.toml`. List both. A pinned Cargo wrapper can also supply a vendor directory
  in the Nix store. Keep `Cargo.lock` in the inputs in either case.
  The settings of the host do not count. Of the project, those in the
  directory of the package and above it do, as if Cargo ran there. Do not set `rustc-wrapper` or a
  `runner` there, because Build uses both itself: such a value has no effect or makes Cargo stop. Tests run on the
  host, so they need its platform as `target`.
- A package builds with its default features. The lock must be up to date, because `--frozen` is always set.
- A build does not see files with the word `test` in the directory `tests` of a package, so an edit of them leaves it
  as it is. If a build needs such a file, list it without the word and run it with a `rust-test` of its own. If
  `Cargo.toml` has a `[[test]]`, name its `path` there.
- Build scripts and macros are code of the project that runs during the build. With pinned tools they cannot read
  other files of the host, apart from the [Nix store and a few more](reuse.md#build-reuse). With tools that can change,
  they can, and nothing is reused. Nothing ever keeps them from using the network or the time, and a result that
  depends on either stays in the cache.
- With `native ["sqlite3"]`, `#[link(name = "sqlite3")]` finds the library, and `SQLITE3_LIB_DIR` and
  `SQLITE3_INCLUDE_DIR` tell a build script where it lies.

A plan names the commands `sangulum-rust`, followed by the rule, what to do, the output, the options
and the root sources.

```sh
sangulum-rust rust-program program build/hello --release -- app/src/main.rs
sangulum-rust rust-program test '' -- app/src/main.rs app/tests/output.rs
```

The name stands for a [fixed shell script](../src/rules/rust.blood) that `verify` passes to `sh`. It asks
Cargo which crate has this source and runs `cargo build`, `cargo check` or `cargo test` for its package. Messages and
programs have paths relative to the project, so the place of the workspace changes nothing in them. Only a path that
the code itself asks for at build time, such as `env!("CARGO_MANIFEST_DIR")`, is the one of the workspace.
The rules for [native code](#native-code) apply to Rust as well.
