#!/bin/sh
# E59-S04: the browser grading profiled in wasm and natively on the fixture
# game, one stream on one core (no other job), native and wasm interleaved
# per rung so both see the same machine state.
set -e
N=./node
out=seq
mkdir -p $out
uname -a > $out/host.txt; nproc >> $out/host.txt; grep -m1 'model name' /proc/cpuinfo >> $out/host.txt || true
for n in 20000 200000 1000000; do
  ./grade-wasm-native profile training-game.txt $n > $out/native-$n.csv 2> $out/native-$n.err
  $N wasm/run/wasi-run.mjs grade-wasm.wasm profile training-game.txt $n > $out/wasm-$n.csv 2> $out/wasm-$n.err
  if [ $n = 200000 ]; then
    $N wasm/run/wasi-run.mjs grade-wasm.opt.wasm profile training-game.txt $n > $out/wasmopt-$n.csv 2> $out/wasmopt-$n.err
  fi
done
$N wasm/run/identity.mjs --times $out/reactor.csv > $out/reactor.log 2>&1
$N wasm/run/identity.mjs --dir web/engine-opt --times $out/reactor-opt.csv > $out/reactor-opt.log 2>&1
echo done
