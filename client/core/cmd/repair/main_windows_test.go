package main

import "testing"

func TestHelperProgramReadsTheServiceCommandLine(t *testing.T) {
	for command, want := range map[string]string{
		`"C:\Program Files\Myntra\MyntraHelperService.exe" --owner-sid S-1-5-21-1-2-3-1001`: `C:\Program Files\Myntra\MyntraHelperService.exe`,
		`C:\Myntra\MyntraHelperService.exe --owner-sid S-1-5-21-1-2-3-1001`:                 `C:\Myntra\MyntraHelperService.exe`,
		`C:\Tools.exe\Myntra\myntrahelperservice.EXE`:                                       `C:\Tools.exe\Myntra\myntrahelperservice.EXE`,
		`C:\Other\OtherService.exe --owner-sid S-1-5-21-1-2-3-1001`:                         ``,
		``: ``,
	} {
		if got := helperProgram(command); got != want {
			t.Errorf("helperProgram(%q) = %q, want %q", command, got, want)
		}
	}
}
