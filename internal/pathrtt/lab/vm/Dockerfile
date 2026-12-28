# 一台跑指定 Debian 内核的模拟机：SUITE 是 Debian 的版本，KERNEL 是内核包名里的版本。
ARG SUITE=12
FROM --platform=linux/amd64 debian:$SUITE AS guest
ARG KERNEL=6.1.0-59-amd64
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends iproute2 ethtool iputils-ping procps kmod xz-utils >/dev/null 2>&1 \
 && cd /tmp && apt-get download -qq linux-image-$KERNEL && dpkg-deb -x linux-image-*.deb /tmp/k && rm -rf /usr/lib/modules \
 && if [ -d /tmp/k/usr/lib/modules ]; then mv /tmp/k/usr/lib/modules /usr/lib/modules; else mv /tmp/k/lib/modules /usr/lib/modules; fi && mv /tmp/k/boot/vmlinuz-$KERNEL /vmlinuz \
 && rm -rf /tmp/* /var/lib/apt /var/cache/apt /usr/share/doc /usr/share/locale \
 && K=/usr/lib/modules/$KERNEL/kernel && rm -rf $K/sound $K/fs $K/drivers/gpu $K/drivers/media $K/drivers/infiniband $K/drivers/scsi $K/drivers/usb $K/drivers/staging \
 && find $K/drivers/net -name '*.ko*' ! -name 'veth.ko*' ! -name 'tun.ko*' -delete && depmod $KERNEL
FROM debian:13
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends qemu-system-x86 cpio gzip >/dev/null 2>&1
COPY --from=guest / /guest
RUN mv /guest/vmlinuz /vmlinuz && printf '%s\n' '#!/bin/sh' 'export PATH=/usr/sbin:/usr/bin:/sbin:/bin PATHRTT_LAB=1' \
 'mount -t proc p /proc; mount -t sysfs s /sys; mount -t devtmpfs d /dev; mount -t tmpfs t /run; mount -t tmpfs t /tmp; mount -t bpf b /sys/fs/bpf' \
 'for m in veth bridge sch_netem sch_fq cls_bpf cls_u32 act_gact sch_ingress tcp_bbr af_packet ipv6 tun; do modprobe $m 2>/dev/null; done' \
 'ip link set lo up; echo "内核 $(uname -r) $(uname -m)"; . /args; echo b > /proc/sysrq-trigger' > /guest/init && chmod +x /guest/init \
 && cd /guest && find . -xdev | cpio -o -H newc 2>/dev/null | gzip -1 > /base.cpio.gz && rm -rf /guest && ls -l /base.cpio.gz /vmlinuz
