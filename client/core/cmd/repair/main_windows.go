// Command MyntraRepair undoes what the Windows uninstaller would have for a Myntra
// removed without it: the Helper service, the kill switch's filters, strict mode
// and the WSL guard. MyntraRepair.command beside it does the same on macOS.
//
// Concord's portable zip, last shipped with 4.4.5, carries it as "Uninstall
// Myntra.exe": beside a portable copy it runs the Helper commands that the
// installed copy's uninstaller runs.
package main

import (
	"bufio"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"time"
	"unsafe"

	"core/cmd/repair/plan"
	"core/killswitch"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/svc"
	"golang.org/x/sys/windows/svc/mgr"
)

const (
	elevatedFlag = "--elevated"
	issuesURL    = "https://github.com/Link2theWorld/Myntra/issues"
	stopTimeout  = 10 * time.Second
)

type step struct {
	zh, en string
	run    func() error
}

var repairSteps = []step{
	{"清理失效的后台服务", "Removing a background service whose program is gone", removeDeadHelpers},
	{"撤掉断网拦截", "Lifting the block", killswitch.Release},
	{"关掉严格模式", "Turning strict mode off", killswitch.DisableStrict},
	{"还原 WSL 的网络设置", "Restoring WSL's network settings", killswitch.RemoveWSLGuard},
}

func main() {
	folder, portable := portableCopy()
	title, run := "Myntra 修复工具 · Myntra Repair", repair
	if portable {
		title, run = "卸载 Myntra · Uninstall Myntra", func() int { return uninstall(folder) }
	}
	say("", title, "")
	if windows.GetCurrentProcessToken().IsElevated() {
		code := run()
		pause()
		os.Exit(code)
	}
	if len(os.Args) > 1 && os.Args[1] == elevatedFlag {
		say("没拿到管理员权限，什么都没改。", "Nothing was changed: this needs an administrator.")
		pause()
		os.Exit(1)
	}
	if portable {
		say("它会注销 Myntra 的后台服务、撤掉断网拦截并关掉严格模式，然后你就可以删掉这个文件夹。请在接下来弹出的窗口里点“是”。",
			"It removes Myntra's background service, lifts its block and turns strict mode off, so that you can delete this folder. Choose Yes in the prompt that follows.")
	} else {
		say("它会撤掉 Myntra 留下的断网拦截，并关掉严格模式。请在接下来弹出的窗口里点“是”。",
			"It lifts the block Myntra left behind and turns strict mode off. Choose Yes in the prompt that follows.")
	}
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

// Inno Setup writes unins000.exe beside an installed copy, which has its own uninstaller.
func portableCopy() (folder string, portable bool) {
	exe, err := os.Executable()
	if err != nil {
		return "", false
	}
	folder = filepath.Dir(exe)
	return folder, exists(helperIn(folder)) && !exists(filepath.Join(folder, "unins000.exe"))
}

func helperIn(folder string) string {
	return filepath.Join(folder, plan.Concord.Service+".exe")
}

func uninstall(folder string) int {
	if appRunsFrom(folder) {
		say("Myntra 还在运行，什么都没改。先从托盘图标退出 Myntra，再运行一次。",
			"Nothing was changed: Myntra is still running. Quit it from its tray icon and run this again.")
		return 1
	}
	commands, keeper, err := planUninstall(folder)
	if err != nil {
		say("没能查清电脑上装着哪几份 Myntra，什么都没改。把这个窗口截图发到：",
			"Nothing was changed: the copies of Myntra on this computer could not be told apart. Post a screenshot of this window at:",
			"  "+issuesURL, err.Error())
		return 1
	}
	if keeper == "" {
		say("做完以后，这台电脑不再受 Myntra 保护，会直接用真实 IP 上网。正在运行的 AI 程序先关掉。",
			"Afterwards Myntra no longer protects this computer, which connects directly from your real IP address. Close any AI program that is running.")
	}
	if len(commands) > 0 && !confirm() {
		say("", "什么都没改。", "Nothing was changed.")
		return 1
	}
	for i, command := range commands {
		if err := report(i, len(commands), uninstallStep(folder, command)); err != nil {
			explainStop(i)
			return 1
		}
	}
	fmt.Println()
	if keeper == "" {
		say("卸载完成：后台服务、断网拦截和严格模式都没有了。还上不了网的话，重启一次电脑。",
			"Done: the background service, the block and strict mode are gone. If the computer is still offline, restart it.")
	} else {
		say("这台电脑上还有另一份 Myntra，断网拦截和严格模式归它管，没有动：",
			"Another copy of Myntra is on this computer. The block and strict mode are its own and were left alone:",
			"  "+keeper)
	}
	say("", "关掉这个窗口，就可以删掉这个文件夹：", "Close this window, and this folder can be deleted:", "  "+folder)
	return 0
}

func planUninstall(folder string) (commands []string, keeper string, err error) {
	manager, err := mgr.Connect()
	if err != nil {
		return nil, "", err
	}
	defer manager.Disconnect()
	var helpers [2]plan.Helper
	for i, edition := range []plan.Edition{plan.Concord, plan.Standard} {
		service, helper, err := openHelper(manager, edition)
		if err != nil {
			return nil, "", err
		}
		if service != nil {
			service.Close()
		}
		helper.Ours = helper.Program != "" && sameFile(filepath.Dir(helper.Program), folder)
		helpers[i] = helper
	}
	commands, keeper = plan.Uninstall(helpers[0], helpers[1])
	return commands, keeper, nil
}

func uninstallStep(folder, command string) step {
	run := func() error {
		out, err := exec.Command(helperIn(folder), command).CombinedOutput()
		if err != nil {
			return fmt.Errorf("%s %s: %w\n%s", plan.Concord.Service, command, err, out)
		}
		return nil
	}
	if command == plan.RemoveService {
		return step{"注销后台服务", "Removing the background service", run}
	}
	return step{"撤掉断网拦截、关掉严格模式、还原 WSL 的网络设置", "Lifting the block, turning strict mode off and restoring WSL's network settings", func() error {
		if err := run(); err != nil {
			return err
		}
		return stillHeld()
	}}
}

func stillHeld() error {
	blocked, err := killswitch.Installed()
	if err != nil {
		return err
	}
	strict, _, err := killswitch.Strict()
	if err != nil {
		return err
	}
	if blocked || strict {
		return fmt.Errorf("still in place: block %v, strict mode %v", blocked, strict)
	}
	return nil
}

func explainStop(done int) {
	say("", fmt.Sprintf("停在第 %d 步，后面的没有做。先别删这个文件夹。", done+1),
		fmt.Sprintf("It stopped at step %d and went no further. Do not delete this folder yet.", done+1))
	if err := stillHeld(); err != nil {
		say("断网拦截或严格模式还在，这台电脑可能上不了网。", "The block or strict mode is still in place, so this computer may be offline.")
	}
	say("重启一次电脑，再运行一次，它会接着做完。还不行的话，把这个窗口截图发到：",
		"Restart the computer and run this again to finish. If that fails, post a screenshot of this window at:",
		"  "+issuesURL)
}

func report(index, total int, step step) error {
	fmt.Printf("[%d/%d] %s · %s ... ", index+1, total, step.zh, step.en)
	err := step.run()
	if err != nil {
		fmt.Printf("失败 FAILED\n      %v\n", err)
		return err
	}
	fmt.Println("OK")
	return nil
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
	for i, step := range repairSteps {
		if report(i, len(repairSteps), step) != nil {
			failed = true
		}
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

// A Helper starts as SYSTEM at every boot, so one whose program was deleted with
// its folder runs whatever another account puts back at that path. A deleted folder
// still holds the program of a Helper that was running, so the app decides too.
func removeDeadHelpers() error {
	manager, err := mgr.Connect()
	if err != nil {
		return err
	}
	defer manager.Disconnect()
	return errors.Join(
		removeDeadHelper(manager, plan.Concord),
		removeDeadHelper(manager, plan.Standard),
	)
}

func removeDeadHelper(manager *mgr.Mgr, edition plan.Edition) error {
	service, helper, err := openHelper(manager, edition)
	if service == nil || err != nil {
		return err
	}
	defer service.Close()
	if !helper.Dead() {
		return nil
	}
	stopErr := stopService(service)
	err = service.Delete()
	if errors.Is(err, windows.ERROR_SERVICE_MARKED_FOR_DELETE) {
		err = nil
	}
	return errors.Join(stopErr, err)
}

func openHelper(manager *mgr.Mgr, edition plan.Edition) (*mgr.Service, plan.Helper, error) {
	service, err := manager.OpenService(edition.Service)
	if errors.Is(err, windows.ERROR_SERVICE_DOES_NOT_EXIST) || errors.Is(err, windows.ERROR_SERVICE_MARKED_FOR_DELETE) {
		return nil, plan.Helper{}, nil
	}
	if err != nil {
		return nil, plan.Helper{}, err
	}
	helper, err := readHelper(service, edition)
	if err != nil {
		service.Close()
		return nil, plan.Helper{}, err
	}
	return service, helper, nil
}

func readHelper(service *mgr.Service, edition plan.Edition) (plan.Helper, error) {
	config, err := service.Config()
	if err != nil {
		return plan.Helper{}, err
	}
	program := plan.Program(config.BinaryPathName, edition.Service)
	if !filepath.IsAbs(program) {
		return plan.Helper{}, fmt.Errorf("%s runs %q, which names no %s.exe", edition.Service, config.BinaryPathName, edition.Service)
	}
	helper := plan.Helper{Program: program, Complete: true}
	for _, path := range []string{program, filepath.Join(filepath.Dir(program), edition.App)} {
		if _, err := os.Stat(path); errors.Is(err, os.ErrNotExist) {
			helper.Complete = false
		} else if err != nil {
			return plan.Helper{}, err
		}
	}
	return helper, nil
}

func stopService(service *mgr.Service) error {
	for deadline := time.Now().Add(stopTimeout); time.Now().Before(deadline); time.Sleep(100 * time.Millisecond) {
		status, err := service.Query()
		if err != nil {
			return err
		}
		switch status.State {
		case svc.Stopped:
			return nil
		case svc.StopPending:
			continue
		}
		_, err = service.Control(svc.Stop)
		if err != nil && !errors.Is(err, windows.ERROR_SERVICE_NOT_ACTIVE) && !errors.Is(err, windows.ERROR_SERVICE_CANNOT_ACCEPT_CTRL) {
			return err
		}
	}
	return fmt.Errorf("%s did not stop within %v", service.Name, stopTimeout)
}

// Leaves out concord.exe, which never puts the block back and ends with its Helper's service.
func runningMyntra() []string {
	var names []string
	eachProcess(func(name string, _ uint32) {
		for _, known := range []string{plan.Concord.App, plan.Standard.App, "MyntraCore.exe"} {
			if strings.EqualFold(name, known) && !slices.Contains(names, name) {
				names = append(names, name)
			}
		}
	})
	return names
}

// A program whose path cannot be read counts as this folder's own.
func appRunsFrom(folder string) bool {
	found := false
	eachProcess(func(name string, pid uint32) {
		if strings.EqualFold(name, plan.Concord.App) {
			image, err := imageOf(pid)
			found = found || err != nil || sameFile(filepath.Dir(image), folder)
		}
	})
	return found
}

func imageOf(pid uint32) (string, error) {
	process, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION, false, pid)
	if err != nil {
		return "", err
	}
	defer windows.CloseHandle(process)
	buffer := make([]uint16, windows.MAX_LONG_PATH)
	size := uint32(len(buffer))
	if err := windows.QueryFullProcessImageName(process, 0, &buffer[0], &size); err != nil {
		return "", err
	}
	return windows.UTF16ToString(buffer[:size]), nil
}

func eachProcess(visit func(name string, pid uint32)) {
	snapshot, err := windows.CreateToolhelp32Snapshot(windows.TH32CS_SNAPPROCESS, 0)
	if err != nil {
		return
	}
	defer windows.CloseHandle(snapshot)
	entry := windows.ProcessEntry32{Size: uint32(unsafe.Sizeof(windows.ProcessEntry32{}))}
	for err = windows.Process32First(snapshot, &entry); err == nil; err = windows.Process32Next(snapshot, &entry) {
		visit(windows.UTF16ToString(entry.ExeFile[:]), entry.ProcessID)
	}
}

// Windows gives one folder several spellings: letter case, short names, drives made by subst.
func sameFile(a, b string) bool {
	one, err := os.Stat(a)
	if err != nil {
		return false
	}
	other, err := os.Stat(b)
	return err == nil && os.SameFile(one, other)
}

func exists(path string) bool {
	_, err := os.Stat(path)
	return err == nil
}

func say(lines ...string) {
	for _, line := range lines {
		fmt.Println(line)
	}
}

func confirm() bool {
	say("", "按回车键开始卸载；不想卸载就直接关掉这个窗口。Press Enter to start, or close this window to keep everything.")
	_, err := bufio.NewReader(os.Stdin).ReadString('\n')
	return err == nil
}

func pause() {
	say("", "按回车键关闭这个窗口。Press Enter to close this window.")
	_, _ = bufio.NewReader(os.Stdin).ReadString('\n')
}
