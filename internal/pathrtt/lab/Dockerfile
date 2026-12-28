FROM debian:13
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends clang llvm libbpf-dev linux-libc-dev iproute2 tcpdump iputils-ping procps ca-certificates kmod bpftool ethtool >/dev/null 2>&1; ln -sf /usr/include/$(uname -m)-linux-gnu/asm /usr/include/asm
