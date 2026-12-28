#!/bin/sh
# 模拟“访客 → 中转机 → 落地机 → 网站”，看网站能量到什么。每个场景一个容器、绑一个处理器，同时跑。
#   run.sh [测试名...]        用本机 Docker 的内核
#   VM=12 run.sh [测试名...]  在 Debian 12 内核（6.1）的模拟机里跑，VM=13 是 Debian 13 的（6.12）
# 改了 bpf/pathrtt.bpf.c 要带 BPF=1，重新编译并让内核校验。
# 带 reality、naive 的场景要跑真的核心和网页服务程序，先用 build/xray/build.sh 和 build/caddy-naive/build.sh 编好；
# TestOlder 把其中一个换成以前的，要用 OLD=目录 给出没打补丁的 xray-old、caddy-old。
{ # 读完再跑：跑着的时候改了这个文件也不碍事
set -e
H=$(cd "$(dirname "$0")" && pwd); P=$(dirname "$H"); O=$(mktemp -d); trap 'rm -rf "$O"' EXIT
docker build -q -t rttlab "$H" >/dev/null
if [ "$BPF" = 1 ]; then docker run --rm --privileged -v "$P/bpf:/src" -v "$H:/lab:ro" -w /src rttlab /lab/bpfcheck.sh 30; fi
# 少见的情形，和装在别人也在用的网卡上。
ODD="TestLostAnswer TestOldConnection TestTooBig TestKeepalive TestTidy TestUnheard TestTwoLayers TestTagged"
# 上传：网站放行以后多久来下一批。
PACE="TestUploadPace/narrow TestUploadPace/wide"
CARD="TestAttachAmongOthers TestMeddling TestNothingElseLeaves TestCloseLetsGo TestWaysOut TestRefusedUDP"
# 网站故意用程序可能认不出的办法，让内核抢着回应。
TRICKS="TestTricks/today TestTricks/aligned TestSackTricks/today TestSackTricks/aligned TestRepeatedAcks TestFalseNews TestOpeningTricks TestUnfinishedChecksums"
if [ -n "$VM" ]; then
  case $VM in 12) K=6.1.0-59-amd64 ;; 13) K=6.12.122+deb13-amd64 ;; *) echo "VM 只能是 12 或 13" >&2; exit 2 ;; esac
  docker build -q -t rttvm$VM --build-arg SUITE=$VM --build-arg KERNEL=$K "$H/vm" >/dev/null
  (cd "$P" && GOOS=linux GOARCH=amd64 CGO_ENABLED=0 go test -c -ldflags='-s -w' -o "$O/pathrtt.test" .)
  [ $# = 0 ] && set -- TestHello TestAnswerTakesAck $PACE TestProbes TestUnmarked 'TestDownload/aligned$' 'TestDownload/aligned,.offloaded' 'TestUploadLoss/aligned$' 'TestUploadLoss/aligned,.offloaded$' TestStalledReader/aligned \
    'TestMess/aligned$' 'TestMess/aligned,' $ODD $CARD $TRICKS TestManyQueues
else
  (cd "$P" && GOOS=linux GOARCH=$(docker version -f '{{.Server.Arch}}') CGO_ENABLED=0 go test -c -o "$O/pathrtt.test" .)
  [ $# = 0 ] && set -- TestHello TestAnswerTakesAck $PACE TestProbes TestUnmarked TestDownload/today 'TestDownload/aligned$' TestUploadLoss/today 'TestUploadLoss/aligned$' 'TestUploadLoss/aligned,.nothing.lost' TestStalledReader/today TestStalledReader/aligned \
    'TestDownload/aligned,.offloaded' 'TestUploadLoss/aligned,.offloaded$' 'TestUploadLoss/aligned,.offloaded,' 'TestMess/today$' 'TestMess/aligned$' 'TestMess/aligned,' 'TestMess/aligned.without' $ODD $CARD $TRICKS
fi
if [ -n "$VM" ]; then ARCH=amd64; else ARCH=$(docker version -f '{{.Server.Arch}}'); fi
R=$(cd "$P/../.." && pwd)
for f in xray:"$R/build/xray/dist/xray-linux-$ARCH" caddy:"$R/build/caddy-naive/dist/caddy-naive-linux-$ARCH" ${OLD:+xray-old:"$OLD/xray-old" caddy-old:"$OLD/caddy-old"}; do
  if [ -f "${f#*:}" ]; then cp "${f#*:}" "$O/${f%%:*}"; fi
done
# 系统隔离出来的处理器不收模拟线路的包，不用它们。
CPUS=$(docker run --rm rttlab sh -c 'off=,$(cat /sys/devices/system/cpu/isolated),; for c in $(seq 0 $(($(nproc --all) - 1))); do case $off in *,$c,*) ;; *) echo $c ;; esac; done')
N=$(echo "$CPUS" | wc -l); i=0
for t in "$@"; do
  cpu=$(echo "$CPUS" | sed -n "$((i % N + 1))p")
  if [ -n "$VM" ]; then
    docker run --rm --cpuset-cpus=$cpu -e T="$t" -v "$O:/lab:ro" rttvm$VM sh -c '
      mkdir /x && cd /x && cp /lab/pathrtt.test . && for f in xray caddy xray-old caddy-old; do [ ! -f /lab/$f ] || cp /lab/$f .; done
      printf "/pathrtt.test -test.v -test.short -test.timeout 300s -test.run '"'"'%s'"'"'\n" "$T" > args
      find . | cpio -o -H newc 2>/dev/null | gzip -1 > /x.cpio.gz && cat /base.cpio.gz /x.cpio.gz > /i.cpio.gz
      timeout 400 qemu-system-x86_64 -accel tcg -cpu max -smp 1 -m 1200 -nographic -no-reboot -kernel /vmlinuz -initrd /i.cpio.gz -append "console=ttyS0 quiet rdinit=/init panic=-1 mitigations=off"' > "$O/$i.txt" 2>&1 &
  else
    docker run --rm --privileged --cpuset-cpus=$cpu -e PATHRTT_LAB=1 -v "$O:/lab:ro" rttlab /lab/pathrtt.test -test.v -test.timeout 80s -test.run "$t" > "$O/$i.txt" 2>&1 &
  fi
  i=$((i+1)); [ $((i % N)) != 0 ] || wait
done
wait; i=0; bad=0
for t in "$@"; do
  echo "== $t"; tr -d '\r' < "$O/$i.txt" | sed '/^goroutine [0-9]/,$d' | grep -vE '^=== |^(PASS|FAIL)$|SeaBIOS|iPXE|^Booting|sysrq|^[[:space:]]*$' || true
  grep -q '^--- PASS' "$O/$i.txt" && ! grep -q -- '--- FAIL' "$O/$i.txt" || bad=1; i=$((i+1))
done
exit $bad
}
