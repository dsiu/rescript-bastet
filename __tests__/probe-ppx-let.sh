#!/usr/bin/env bash
set -euo pipefail

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
compiler="$root/node_modules/.bin/rescript"
if [[ $# != 1 || $1 != /* || ! -x $1 || ! -x $compiler ]]; then
  echo "Usage: bash __tests__/probe-ppx-let.sh /absolute/path/to/ppx_let/ppx.exe (requires installed ReScript dependencies)" >&2
  exit 1
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/bastet-ppx-let.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT

mkdir -p "$work/src" "$work/node_modules/ppx-driver" "$work/node_modules/rescript-bastet"
git -C "$root" archive HEAD -- src rescript.json package.json |
  tar -xf - -C "$work/node_modules/rescript-bastet"
ln -s "$root/node_modules/rescript" "$work/node_modules/rescript"
ln -s "$root/node_modules/@rescript" "$work/node_modules/@rescript"
ln -s "$1" "$work/node_modules/ppx-driver/ppx.exe"
cd "$work"

write_config() {
  cat >rescript.json <<EOF
{
  "name": "ppx-let-probe",
  "sources": ["src"],
  "dependencies": ["rescript-bastet"],
  "package-specs": {"module": "esmodule", "in-source": true},
  "suffix": ".res.mjs"$1
}
EOF
}

expect_build_error() {
  if "$compiler" build >build.log 2>&1 || ! grep -F "$1" build.log; then
    cat build.log >&2
    echo "Expected compiler failure: $1" >&2
    exit 1
  fi
}

write_config ', "ppx-flags": [["ppx-driver/ppx.exe", "-as-ppx"]]'
cat >src/Probe.res <<'EOF'
module Syntax = Bastet.PPX_Let.Make(Bastet.Option.Monad)
open Syntax

let bind = input =>
  %bind({
    let value = input
    Some(value + 1)
  })

let map = (left, right) =>
  %map({
    let x = left
    and y = right
    x + y
  })
EOF
expect_build_error "unknown version of OCaml with magic number 'Caml1999M022'"

printf '%s\n' 'let bind input = let%bind value = input in Some (value + 1)' \
  'let map left right = let%map x = left and y = right in x + y' |
  "$1" -impl - >expanded.ml
grep -F 'Let_syntax.bind input ~f:' expanded.ml
grep -F 'Let_syntax.map (Let_syntax.both ' expanded.ml

write_config ''
cat >src/Probe.res <<'EOF'
module Syntax = Bastet.PPX_Let.Make(Bastet.Option.Monad)
open Syntax

let bind = input => Let_syntax.bind(input, ~f=value => Some(value + 1))
EOF
expect_build_error 'This function does not take the argument'

cat >src/Probe.res <<'EOF'
module Syntax = Bastet.PPX_Let.Make(Bastet.Option.Monad)
open Syntax

let bind = input => Let_syntax.bind(input, value => Some(value + 1))
let map = (left, right) => Let_syntax.map(Let_syntax.both(left, right), ~f=((x, y)) => x + y)

if (bind(Some(2)), bind(None), map(Some(2), Some(3)), map(Some(2), None)) !=
  (Some(3), None, Some(5), None) {
  failwith("unexpected PPX helper result")
}
EOF
"$compiler" build
node src/Probe.res.mjs
echo "Direct bind, map, and both calls passed in the standalone consumer."
