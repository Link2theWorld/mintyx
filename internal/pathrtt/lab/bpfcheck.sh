#!/bin/sh
# 编译并让本机内核校验
set -e
clang -O2 -g -Wall -Werror -target bpf -mcpu=v3 -c pathrtt.bpf.c -o pathrtt.bpf.o
llvm-strip -g pathrtt.bpf.o
sha256sum < pathrtt.bpf.c | cut -d' ' -f1 > SOURCE
mount -t bpf bpf /sys/fs/bpf
bpftool prog loadall pathrtt.bpf.o /sys/fs/bpf/p > /tmp/log 2>&1 || { tail -${1:-25} /tmp/log; exit 1; }
for p in pathrtt_out pathrtt_wait pathrtt_leave pathrtt_order pathrtt_in; do bpftool -j prog show pinned /sys/fs/bpf/p/$p | sed 's/,/\n/g' | grep -E '"(name|bytes_xlated|bytes_jited|verified_insns)"' | tr '\n' ' '; echo; done
rm -rf /sys/fs/bpf/p
