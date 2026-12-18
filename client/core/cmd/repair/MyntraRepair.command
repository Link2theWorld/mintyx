#!/bin/sh
# Myntra 修复工具（macOS）· Myntra Repair (macOS)
#
# 没关严格模式就删了 Myntra，这台 Mac 会一直只剩局域网。它撤掉 Myntra 留下的拦截、关掉严格模式，
# 应用已经删掉时，再删掉留下的、以 root 运行的核心副本。
# Removing Myntra with strict mode on leaves this Mac with nothing but the LAN. This lifts the
# block Myntra left, turns strict mode off and, once the app is gone, deletes the copy of its
# core that runs as root.
#
# The paths mirror core/killswitch, and repair_darwin_test.go there keeps them in step.

set -u
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH

data_dir='/Library/Application Support/Myntra'
strict_flag='/Library/Application Support/Myntra/strict'
allowance='/Library/Application Support/Myntra/allow-direct'
boot_rules='/Library/Application Support/Myntra/boot-guard.conf'
boot_daemon='/Library/LaunchDaemons/io.github.link2theworld.myntra.bootguard.plist'
anchor='com.apple/250.MyntraKillSwitch'
token_file='/var/run/myntra-killswitch.token'
core_dir='/Library/Application Support/Myntra/Core'
core_source='/Library/Application Support/Myntra/Core/source'

say() {
  printf '%s\n' "$@"
}

if [ "$(id -u)" -ne 0 ]; then
  say '' 'Myntra 修复工具 · Myntra Repair' '' \
    '它会撤掉 Myntra 留下的断网拦截，并关掉严格模式。' \
    'It lifts the block Myntra left behind and turns strict mode off.' '' \
    '请输入这台 Mac 的开机密码，然后按回车（输入时屏幕上不显示）：' \
    "Enter this Mac's login password, then press Return (nothing shows as you type):"
  if ! sudo -v -p '> '; then
    say '' '没拿到管理员权限，什么都没改。需要管理员账户的密码。' \
      'Nothing was changed: this needs the password of an administrator account.'
    exit 1
  fi
  exec sudo /bin/sh "$0"
fi

if pgrep -x Myntra >/dev/null || pgrep -x MyntraCore >/dev/null; then
  say '' 'Myntra 还在运行，什么都没改。先从菜单栏图标退出 Myntra，再运行一次。' \
    '如果 Myntra 还装着，直接在它的设置里关掉严格模式就行，用不着这个工具。' \
    'Nothing was changed: Myntra is still running. Quit it from its menu bar icon and run this again.' \
    'If Myntra is still installed, turning strict mode off in its settings is all it takes.'
  exit 1
fi

blocking() {
  pfctl -a "$anchor" -s rules 2>/dev/null | grep -q .
}

app_core=$(cat "$core_source" 2>/dev/null)
found=0
say ''

if [ -e "$strict_flag" ] || [ -e "$allowance" ]; then
  found=1
  rm -f "$strict_flag" "$allowance"
  say '✓ 严格模式已关闭 · Strict mode is off'
fi

if [ -e "$boot_daemon" ] || [ -e "$boot_rules" ]; then
  found=1
  launchctl bootout system "$boot_daemon" >/dev/null 2>&1
  rm -f "$boot_daemon" "$boot_rules"
  say '✓ 开机时的拦截已删除 · The block that came back at every startup is gone'
fi

if blocking || [ -e "$token_file" ]; then
  found=1
  pfctl -a "$anchor" -F all >/dev/null 2>&1
  if [ -e "$token_file" ]; then
    pfctl -X "$(cat "$token_file")" >/dev/null 2>&1
    rm -f "$token_file"
  fi
  if ! blocking; then
    say '✓ 眼下的拦截已撤掉 · The block in place now is lifted'
  fi
fi

if [ -d "$core_dir" ]; then
  if [ -n "$app_core" ] && [ -e "$app_core" ]; then
    say "· Myntra 还装着（$app_core），它的核心留着。" \
      '· Myntra is still installed, so its core stays.'
  else
    found=1
    rm -rf "$core_dir"
    say '✓ 留下的核心副本已删除 · The leftover copy of the core is deleted'
  fi
fi
rmdir "$data_dir" 2>/dev/null

left=''
for path in "$strict_flag" "$allowance" "$boot_daemon" "$boot_rules"; do
  if [ -e "$path" ]; then
    left="$left
  $path"
  fi
done
if blocking; then
  left="$left
  pf anchor $anchor"
fi

say ''
if [ -n "$left" ]; then
  say '✗ 这些没能删掉 · These are still in place:' "${left#?}" '' \
    '重启一次电脑后再运行一次。还不行的话，把这个窗口截图发到：' \
    'Restart the Mac and run this again. If that fails, post a screenshot of this window at:' \
    '  https://github.com/Link2theWorld/Myntra/issues'
  exit 1
fi
if [ "$found" -eq 0 ]; then
  say '这台 Mac 上没有 Myntra 留下的拦截，断网不是它造成的。' \
    'Myntra left no block on this Mac, so it is not what keeps it offline.'
  exit 0
fi
say '修复完成，网络应该已经恢复。还上不了网的话，重启一次电脑。' \
  'Done: the network should be back. If it is still offline, restart the Mac.'
