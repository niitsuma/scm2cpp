# What the packages' regenerate.sh share; read by them (`. generate.sh'), not run.
#
# A package ships the C++ of some kernels of examples/kernel-only/, one
# library or several; each library is a *unit*, one Scheme file that
# includes its kernels, translated with -M.  Set $here (the package) and
# $out (its _generated/) first.  Needs Racket and the translator;
# installing a package does not: the generated sources are committed.
repo=$(cd "$here/../.." && pwd)
cd "$repo"
: "${PLTCOLLECTS:=}"
if [ -z "$PLTCOLLECTS" ] &&
   ! racket -e '(require (only-in rkanren nullo never-pairo))' >/dev/null 2>&1; then
    PLTCOLLECTS="$repo/vendor:"
fi
export PLTCOLLECTS
raco make scm2cpp-file.scm

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
units=

# unit NAME "KERNEL.." "FLAG.." DIR LOADER FIND [ARG]
#   The kernels KERNEL.scm as NAME.hpp, NAME.cpp and NAME_capi.cpp in
#   $out/DIR, and the Python loader as $out/LOADER.py, which finds the
#   built library by FIND(ARG) of the package's _libfind.py instead of
#   expecting a fixed name beside it.  The units are translated side by
#   side; `generated' waits for them.
unit() {
    translate_unit "$@" &
    units="$units $!:$5"
}
translate_unit() {
    d=$tmp/$5; mkdir -p "$d/kernels" "$out/$4"
    cp examples/kernel-only/*.scm "$d/kernels/"
    for k in $2; do echo "(include \"kernels/$k.scm\")"; done > "$d/$1.scm"
    racket scm2cpp-file.scm -t scm2c.typ $3 -M "$d/$1.scm" >"$d/log" 2>&1 || return 1
    cp "$d/$1.hpp" "$d/$1.cpp" "$d/$1_capi.cpp" "$out/$4/"
    sed "s|^_lib = ctypes.CDLL(.*)\$|from .._libfind import $6 as _$6\n\n_lib = _$6(${7:+\"$7\"})|" "$d/$1.py" > "$out/$5.py"
}
# generated: every unit has been written, or the script stops here with
# the log of one that has not.  A unit's log stays in $tmp/LOADER/log.
generated() {
    for u in $units; do
        wait "${u%%:*}" || { cat "$tmp/${u#*:}/log" >&2; echo "${u#*:}: not translated" >&2; exit 1; }
        grep '^warning' "$tmp/${u#*:}/log" >&2 || true
    done
}
