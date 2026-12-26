package plan

import (
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"
)

func TestProgramReadsTheServiceCommandLine(t *testing.T) {
	for _, c := range []struct {
		service, command, want string
	}{
		{Standard.Service, `"C:\Program Files\Myntra\MyntraHelperService.exe" --owner-sid S-1-5-21-1-2-3-1001`, `C:\Program Files\Myntra\MyntraHelperService.exe`},
		{Standard.Service, `C:\Myntra\MyntraHelperService.exe --owner-sid S-1-5-21-1-2-3-1001`, `C:\Myntra\MyntraHelperService.exe`},
		{Standard.Service, `C:\Tools.exe\Myntra\myntrahelperservice.EXE`, `C:\Tools.exe\Myntra\myntrahelperservice.EXE`},
		{Concord.Service, `"C:\Users\Me\Downloads\Myntra Concord\MyntraConcordHelper.exe" --owner-sid S-1-5-21-1-2-3-1001`, `C:\Users\Me\Downloads\Myntra Concord\MyntraConcordHelper.exe`},
		{Concord.Service, `D:\便携版\MyntraConcordHelper.exe --owner-sid S-1-5-21-1-2-3-1001`, `D:\便携版\MyntraConcordHelper.exe`},
		{Concord.Service, `D:\İİİ\MyntraConcordHelper.exe --owner-sid S-1-5-21-1-2-3-1001`, `D:\İİİ\MyntraConcordHelper.exe`},
		{Concord.Service, `"C:\Program Files\Myntra\MyntraHelperService.exe" --owner-sid S-1-5-21-1-2-3-1001`, ``},
		{Concord.Service, `C:\Other\OtherService.exe --owner-sid S-1-5-21-1-2-3-1001`, ``},
		{Concord.Service, ``, ``},
	} {
		if got := Program(c.command, c.service); got != c.want {
			t.Errorf("Program(%q, %q) = %q, want %q", c.command, c.service, got, c.want)
		}
	}
}

func TestAHelperIsDeadOnceItsFolderNoLongerRunsMyntra(t *testing.T) {
	for _, c := range []struct {
		name   string
		helper Helper
		want   bool
	}{
		{"not registered", Helper{}, false},
		{"program and app in place", Helper{Program: "elsewhere", Complete: true}, false},
		{"program or app deleted", Helper{Program: "elsewhere"}, true},
	} {
		if got := c.helper.Dead(); got != c.want {
			t.Errorf("%s: Dead() = %v, want %v", c.name, got, c.want)
		}
	}
}

func TestUninstallLeavesWhatAnotherCopyStillUses(t *testing.T) {
	const (
		portable = `D:\Portable\MyntraConcordHelper.exe`
		other    = `C:\Program Files\Myntra Concord\MyntraConcordHelper.exe`
		standard = `C:\Program Files\Myntra\MyntraHelperService.exe`
	)
	all := []string{RemoveService, Release}
	for _, c := range []struct {
		name              string
		concord, standard Helper
		commands          []string
		keeper            string
	}{
		{"no service, as after a run that stopped halfway", Helper{}, Helper{}, all, ""},
		{"its own service", Helper{Program: portable, Ours: true, Complete: true}, Helper{}, all, ""},
		{"its own service, the app already deleted", Helper{Program: portable, Ours: true}, Helper{}, all, ""},
		{"a service left where the folder used to be", Helper{Program: other}, Helper{}, all, ""},
		{"an installed Concord that owns the service", Helper{Program: other, Complete: true}, Helper{}, nil, other},
		{"the standard edition beside its own service", Helper{Program: portable, Ours: true, Complete: true}, Helper{Program: standard, Complete: true}, []string{RemoveService}, standard},
		{"the standard edition alone", Helper{}, Helper{Program: standard, Complete: true}, []string{RemoveService}, standard},
		{"what is left of a deleted standard edition", Helper{Program: portable, Ours: true, Complete: true}, Helper{Program: standard}, all, ""},
		{"both other copies", Helper{Program: other, Complete: true}, Helper{Program: standard, Complete: true}, nil, other},
	} {
		commands, keeper := Uninstall(c.concord, c.standard)
		if !reflect.DeepEqual(commands, c.commands) || keeper != c.keeper {
			t.Errorf("%s: Uninstall() = %q, %q, want %q, %q", c.name, commands, keeper, c.commands, c.keeper)
		}
	}
}

func TestUninstallRunsWhatTheInstallersUninstallerRuns(t *testing.T) {
	script, err := os.ReadFile(filepath.Join("..", "..", "..", "..", "windows", "packaging", "exe", "concord.iss"))
	if err != nil {
		t.Fatal(err)
	}
	_, steps, found := strings.Cut(string(script), "procedure CurUninstallStepChanged")
	if !found {
		t.Fatal("concord.iss has no uninstall steps")
	}
	commands, _ := Uninstall(Helper{}, Helper{})
	for _, command := range commands {
		_, after, found := strings.Cut(steps, "RunHelper('"+command+"')")
		if !found {
			t.Fatalf("concord.iss does not run %q after the commands before it", command)
		}
		steps = after
	}
	if strings.Contains(steps, "RunHelper(") {
		t.Error("concord.iss runs a Helper command this uninstaller does not")
	}
}

func TestTheEditionsAreNamedAsTheHelperNamesThem(t *testing.T) {
	names, err := os.ReadFile(filepath.Join("..", "..", "..", "..", "services", "helper", "src", "edition.rs"))
	if err != nil {
		t.Fatal(err)
	}
	for _, edition := range []Edition{Concord, Standard} {
		for _, line := range []string{
			`SERVICE_NAME: &str = "` + edition.Service + `";`,
			`APP_EXECUTABLE: &str = "` + edition.App + `";`,
		} {
			if !strings.Contains(string(names), line) {
				t.Errorf("edition.rs has no %s", line)
			}
		}
	}
}
