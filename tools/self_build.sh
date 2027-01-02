#!/usr/bin/env bash
# Lets Sangulum Build build itself, as `just build` and CI do. Blood builds stage 1, stage 1 builds stage 2
# and stage 2 builds stage 3. Stages 2 and 3 start without a cache and must run every Blood test that needs
# no Engine. They must be the same bytes. Only then are the programs of stage 3 copied to build/.
#
# Needs the environment of `verify`, see docs/cli.md.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
: "${SANGULUM_ENGINE:?must be the absolute path of the Engine executable}"

work=$(mktemp -d "${TMPDIR:-/tmp}/sangulum-self-build.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT

programs=(sangulum sangulum-lang)
progress=off
if [[ -t 1 && -t 2 && -z ${CI:-} && -z ${NO_COLOR:-} && ${TERM:-dumb} != dumb ]]; then
    case ${SANGULUM_BUILD_PROGRESS:-auto} in
        auto|tty)
            progress=tty
            if [[ ${COLORTERM:-} == truecolor || ${COLORTERM:-} == 24bit || $TERM == *-direct ]]; then
                red=$'\033[1;38;2;255;40;68m'
                sand=$'\033[1;38;2;237;220;194m'
            elif [[ $TERM == *256color* ]]; then
                red=$'\033[1;38;5;197m'
                sand=$'\033[1;38;5;223m'
            else
                red=$'\033[1;31m'
                sand=$'\033[1m'
            fi
            if size=$(stty size <&2 2>/dev/null) && [[ ${size##* } =~ ^[1-9][0-9]*$ ]]; then
                export COLUMNS=${size##* }
                if (( COLUMNS < 40 )); then progress=off; fi
            fi
            ;;
    esac
fi

stage() {
    if [[ $progress == tty ]]; then
        printf '\n  %s%s / 3\033[0m  %s%s\033[0m\n' "$red" "$1" "$sand" "$2"
    else
        printf 'stage%s: %s\n' "$1" "$3"
    fi
}

# Builds and tests every program with the Build executable $1 for the stage $2.
build_stage() {
    local report
    stage "${2#stage}" "$3" "build and test with $1"
    report=$(SANGULUM_BUILD_PROGRESS=$progress SANGULUM_BUILD_HOME=$work/$2 "$1" verify sangulum-lang --keep-outputs programs --json)
    python3 -B tools/check_report.py verify "${programs[@]}" <<< "$report"
}

stage 1 "Bootstrap with Blood" "build with blood"
blood --frozen build sangulum_build.main -o "$work/stage1"
build_stage "$work/stage1" stage2 "Build and test with Sangulum"
stage2=$work/stage2/outputs/programs/build
build_stage "$stage2/sangulum" stage3 "Rebuild with an empty cache"
stage3=$work/stage3/outputs/programs/build

for program in "${programs[@]}"; do
    cmp "$stage2/$program" "$stage3/$program"
    sha256sum "$stage3/$program" | sed "s| .*|  $program|"
done
if [[ $progress == tty ]]; then
    printf '\n  %s✓ Reproducible\033[0m\n    Stages 2 and 3 match byte for byte.\n    All listed tests ran twice.\n' "$sand"
else
    printf '%s\n' "stage2 and stage3 are identical, and both ran every listed test"
fi
"$stage3/sangulum" engine --version

mkdir -p build
for program in "${programs[@]}"; do install -T -m 755 "$stage3/$program" "build/$program"; done
