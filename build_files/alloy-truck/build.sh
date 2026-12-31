#!/bin/bash
# Builds the logbook add-on: build.sh OUT. For Linux always, and for the game under Proton
# when the Windows compiler is here (it is, in the image's build).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=$1; mkdir -p "$out"
flags=(-x c++ -std=c++17 -O2 -Wall -Wextra -fno-exceptions -fno-rtti -fvisibility=hidden -shared -s)
gcc "${flags[@]}" -fPIC -o "$out/alloy-logbook.so" "$here/logbook.cpp"
if command -v x86_64-w64-mingw32-gcc > /dev/null; then
    x86_64-w64-mingw32-gcc "${flags[@]}" -static-libgcc -o "$out/alloy-logbook.dll" "$here/logbook.cpp"
elif [ "${NEED_DLL:-}" = 1 ]; then echo "the Windows compiler is missing" >&2; exit 1; fi
cp "$here/scs/sdk_license.txt" "$out/SCS-LICENSE.txt"
ls -l "$out"
