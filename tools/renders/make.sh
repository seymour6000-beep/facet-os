#!/usr/bin/env bash
# Renders every Alloy background and the metal logo with Blender (pip install bpy; about two
# hours on two cores), then cuts them into the sizes the PC uses. Run: tools/renders/make.sh [WORKDIR]
cd "$(dirname "$0")"; export W="${1:-/tmp/r3}"; mkdir -p "$W/full" "$W/lf"
gcc -O3 -march=native -ffast-math -o "$W/erode" erode.c -lm
[ -s "$W/h7.f32" ] || "$W/erode" 1536 7 900000 5 "$W/h7.f32"
[ -s "$W/h21.f32" ] || "$W/erode" 1536 21 900000 4 "$W/h21.f32"
go(){ [ -s $W/full/$2_$3.png ] || { timeout 3000 python3 $1.py $2 $4 $5 $6 $W/full/$2_$3.tmp.png >/dev/null 2>$W/full/$2.err; mv $W/full/$2_$3.tmp.png $W/full/$2_$3.png; echo "$(date +%T) $2 $3"; }; }
python3 logo.py frames 600 420 40 $W/lf >/dev/null 2>&1; echo "$(date +%T) logo"
python3 logo.py mark 936 648 96 $W/full/mark.png >/dev/null 2>&1
for s in aluminium night copper steel liquid heat turned; do go metal $s w 3840 2160 18; go metal $s p 1080 1920 18; done
for s in firstlight nighthaul redrock dunes ocean aurora; do go land $s w 3840 2160 18; go land $s p 1080 1920 18; done
for k in 0 1 2 3 4 5; do [ -s $W/full/move_$k.png ] || python3 land.py auroramove 2560 1080 16 $W/full/move_$k.png >/dev/null 2>&1; echo "$(date +%T) move $k"; done
python3 pack.py "$W/full" "$W/lf"
