// Command MyntraRepair undoes what the Windows uninstaller would have for a Myntra
// removed without it: the Helper service, the kill switch's filters, strict mode
// and the WSL guard. MyntraRepair.command beside it does the same on macOS.
package main

import (
	"bufio"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"unsafe"

	"core/killswitch"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/svc/mgr"
)

const (
	elevatedFlag  = "--elevated"
	issuesURL     = "https://github.com/Link2theWorld/Myntra/issues"
	helperService = "MyntraHelperService"
)

var steps = []struct {
	zh, en string
	run    func() error
}{
	{"清理失效的 Helper 服务", "Removing a Helper service whose program is gone", removeOrphanHelper},
	{"撤掉断网拦截", "Lifting the block", killswitch.Release},
	{"关掉严格模式", "Turning strict mode off", killswitch.DisableStrict},
	{"还原 WSL 的网络设置", "Restoring WSL's network settings", killswitch.RemoveWSLGuard},
}

func main() {
	say("", "Myntra 修复工具 · Myntra Repair", "")
	if windows.GetCurrentProcessToken().IsElevated() {
		code := repair()
		pause()
		os.Exit(code)
	}
	if len(os.Args) > 1 && os.Args[1] == elevatedFlag {
		say("没拿到管理员权限，什么都没改。", "Nothing was changed: this needs an administrator.")
		pause()
		os.Exit(1)
	}
	say("它会撤掉 Myntra 留下的断网拦截，并关掉严格模式。请在接下来弹出的窗口里点“是”。",
		"It lifts the block Myntra left behind and turns strict mode off. Choose Yes in the prompt that follows.")
	err := relaunchElevated()
	if err == nil {
		return
	}
	if errors.Is(err, windows.ERROR_CANCELLED) {
		say("", "没拿到管理员权限，什么都没改。", "Nothing was changed: the administrator prompt was declined.")
	} else {
		say("", "管理员窗口没能打开，什么都没改。", "Nothing was changed: the administrator window did not open.", err.Error())
	}
	pause()
	os.Exit(1)
}

func repair() int {
	if running := runningMyntra(); len(running) > 0 {
		say("Myntra 还在运行（"+strings.Join(running, "、")+"），什么都没改。先从托盘图标退出 Myntra，再运行一次。",
			"如果 Myntra 还装着，在它的设置里关掉严格模式，或者用它的卸载程序卸载就行，用不着这个工具。",
			"Nothing was changed: Myntra is still running. Quit it from its tray icon and run this again.",
			"If Myntra is still installed, turn strict mode off in its settings or remove it with its uninstaller.")
		return 1
	}
	blocked, _ := killswitch.Installed()
	strict, _, _ := killswitch.Strict()
	failed := false
	for i, step := range steps {
		fmt.Printf("[%d/%d] %s · %s ... ", i+1, len(steps), step.zh, step.en)
		if err := step.run(); err != nil {
			failed = true
			fmt.Printf("失败 FAILED\n      %v\n", err)
			continue
		}
		fmt.Println("OK")
	}
	fmt.Println()
	switch {
	case failed:
		say("有几步没做成。重启一次电脑后再运行一次；还不行的话，把这个窗口截图发到：",
			"Some steps failed. Restart the computer and run this again. If that fails, post a screenshot of this window at:",
			"  "+issuesURL)
		return 1
	case !blocked && !strict:
		say("这台电脑上原本就没有 Myntra 的拦截，断网不是它造成的。",
			"Myntra left no block on this computer, so it is not what keeps it offline.")
	default:
		say("修复完成，网络应该已经恢复。还上不了网的话，重启一次电脑。",
			"Done: the network should be back. If it is still offline, restart the computer.")
	}
	return 0
}

// The elevated copy runs in a console of its own, which pause keeps open.
func relaunchElevated() error {
	exe, err := os.Executable()
	if err != nil {
		return err
	}
	ptrs := make([]*uint16, 4)
	for i, s := range []string{"runas", exe, elevatedFlag, filepath.Dir(exe)} {
		if ptrs[i], err = windows.UTF16PtrFromString(s); err != nil {
			return err
		}
	}
	return windows.ShellExecute(0, ptrs[0], ptrs[1], ptrs[2], ptrs[3], windows.SW_SHOWNORMAL)
}

// The Helper starts as SYSTEM at every boot, so one whose program was deleted
// with its folder runs whatever another account puts back at that path. One
// whose program is still there belongs to an install and stays.
func removeOrphanHelper() error {
	manager, err := mgr.Connect()
	if err != nil {
		return err
	}
	defer manager.Disconnect()
	service, err := manager.OpenService(helperService)
	if errors.Is(err, windows.ERROR_SERVICE_DOES_NOT_EXIST) || errors.Is(err, windows.ERROR_SERVICE_MARKED_FOR_DELETE) {
		return nil
	}
	if err != nil {
		return err
	}
	defer service.Close()
	config, err := service.Config()
	if err != nil {
		return err
	}
	program := helperProgram(config.BinaryPathName)
	if !filepath.IsAbs(program) {
		return fmt.Errorf("%s runs %q, which names no %s.exe", helperService, config.BinaryPathName, helperService)
	}
	if _, err := os.Stat(program); !errors.Is(err, os.ErrNotExist) {
		return err
	}
	err = service.Delete()
	if errors.Is(err, windows.ERROR_SERVICE_MARKED_FOR_DELETE) {
		return nil
	}
	return err
}

func helperProgram(command string) string {
	name := strings.ToLower(helperService + ".exe")
	end := strings.Index(strings.ToLower(command), name)
	if end < 0 {
		return ""
	}
	return strings.TrimPrefix(strings.TrimSpace(command[:end+len(name)]), `"`)
}

func runningMyntra() []string {
	snapshot, err := windows.CreateToolhelp32Snapshot(windows.TH32CS_SNAPPROCESS, 0)
	if err != nil {
		return nil
	}
	defer windows.CloseHandle(snapshot)
	var names []string
	entry := windows.ProcessEntry32{Size: uint32(unsafe.Sizeof(windows.ProcessEntry32{}))}
	for err = windows.Process32First(snapshot, &entry); err == nil; err = windows.Process32Next(snapshot, &entry) {
		name := windows.UTF16ToString(entry.ExeFile[:])
		if (strings.EqualFold(name, "Myntra.exe") || strings.EqualFold(name, "MyntraCore.exe")) && !slices.Contains(names, name) {
			names = append(names, name)
		}
	}
	return names
}

func say(lines ...string) {
	for _, line := range lines {
		fmt.Println(line)
	}
}

func pause() {
	say("", "按回车键关闭这个窗口。Press Enter to close this window.")
	_, _ = bufio.NewReader(os.Stdin).ReadString('\n')
}
