#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd "$(dirname "$0")/.." && pwd)
BUILD_DIR="$ROOT_DIR/build/vcs"
mkdir -p "$BUILD_DIR"

# VCS compile
vcs -full64 -sverilog -timescale=1ns/1ps \
  -f "$ROOT_DIR/sim/filelist.f" \
  -top tb_dee_aes256_ctr \
  -o "$BUILD_DIR/simv" \
  +lint=all,noVCDE \
  -debug_access+all

# Run
"$BUILD_DIR/simv" +vcs+lic+wait

