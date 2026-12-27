//go:build windows

package core

import (
	"errors"
	"fmt"
	"os"
	"unsafe"

	"golang.org/x/sys/windows"
)

const (
	reparseTagNameSurrogate = 0x20000000
	dirWriteRights          = windows.FILE_WRITE_DATA | windows.FILE_APPEND_DATA
)

type fileAttributeTagInfo struct {
	FileAttributes uint32
	ReparseTag     uint32
}

var windowsProcessIdentity = currentWindowsProcessIdentity

func isServiceAccountSID(sid *windows.SID) bool {
	return sid != nil &&
		(sid.IsWellKnown(windows.WinLocalSystemSid) ||
			sid.IsWellKnown(windows.WinLocalServiceSid) ||
			sid.IsWellKnown(windows.WinNetworkServiceSid))
}

func currentWindowsProcessIdentity() (string, bool, error) {
	tok := windows.GetCurrentProcessToken()
	user, err := tok.GetTokenUser()
	if err != nil {
		return "", false, err
	}
	if user == nil || user.User.Sid == nil {
		return "", false, errors.New("process token has no user SID")
	}
	return user.User.Sid.String(), isServiceAccountSID(user.User.Sid), nil
}

func isInteractiveElevatedToken(tok windows.Token) bool {
	if tok.IsElevated() {
		return true
	}
	adminSID, err := windows.CreateWellKnownSid(windows.WinBuiltinAdministratorsSid)
	if err != nil {
		return true
	}
	isAdmin, err := tok.IsMember(adminSID)
	return err != nil || isAdmin
}

func isProcessElevated() bool {
	tok := windows.GetCurrentProcessToken()
	user, err := tok.GetTokenUser()
	if err != nil || user == nil || user.User.Sid == nil {
		return true
	}
	if isServiceAccountSID(user.User.Sid) {
		return true
	}
	return isInteractiveElevatedToken(tok)
}

func isNameSurrogateReparse(h windows.Handle, attrs uint32) (bool, error) {
	if attrs&windows.FILE_ATTRIBUTE_REPARSE_POINT == 0 {
		return false, nil
	}
	var tag fileAttributeTagInfo
	err := windows.GetFileInformationByHandleEx(
		h,
		windows.FileAttributeTagInfo,
		(*byte)(unsafe.Pointer(&tag)),
		uint32(unsafe.Sizeof(tag)),
	)
	if err != nil {
		return true, err
	}
	return tag.ReparseTag&reparseTagNameSurrogate != 0, nil
}

func checkWindowsOwnerSecurity(h windows.Handle, expectedSID *windows.SID) error {
	sd, err := windows.GetSecurityInfo(
		h,
		windows.SE_FILE_OBJECT,
		windows.OWNER_SECURITY_INFORMATION|windows.DACL_SECURITY_INFORMATION,
	)
	if err != nil {
		return err
	}
	owner, _, err := sd.Owner()
	if err != nil {
		return err
	}
	if owner.Equals(expectedSID) {
		return nil
	}
	if !owner.IsWellKnown(windows.WinBuiltinAdministratorsSid) {
		return errors.New("home directory is not owned by the invoking user")
	}
	dacl, _, err := sd.DACL()
	if err != nil || dacl == nil {
		return errors.New("home directory has no usable DACL")
	}
	var allowed uint32
	for i := uint32(0); i < uint32(dacl.AceCount); i++ {
		var ace *windows.ACCESS_ALLOWED_ACE
		if err := windows.GetAce(dacl, i, &ace); err != nil {
			return err
		}
		if ace.Header.AceFlags&windows.INHERIT_ONLY_ACE != 0 {
			continue
		}
		sid := (*windows.SID)(unsafe.Pointer(&ace.SidStart))
		if !sid.Equals(expectedSID) {
			continue
		}
		mask := uint32(ace.Mask)
		if mask&(windows.GENERIC_ALL|windows.GENERIC_WRITE) != 0 {
			mask |= dirWriteRights
		}
		switch ace.Header.AceType {
		case windows.ACCESS_DENIED_ACE_TYPE:
			if mask&dirWriteRights != 0 {
				return errors.New("home directory denies write access to the invoking user")
			}
		case windows.ACCESS_ALLOWED_ACE_TYPE:
			allowed |= mask
		}
	}
	if allowed&dirWriteRights != dirWriteRights {
		return errors.New("home directory does not grant write access to the invoking user")
	}
	return nil
}

func openValidatedHomeRoot(dir string, elevated bool) (*os.Root, error) {
	pathPtr, err := windows.UTF16PtrFromString(dir)
	if err != nil {
		return nil, err
	}
	access := uint32(windows.FILE_READ_ATTRIBUTES)
	if elevated {
		access |= windows.READ_CONTROL
	}
	h, err := windows.CreateFile(
		pathPtr,
		access,
		windows.FILE_SHARE_READ|windows.FILE_SHARE_WRITE|windows.FILE_SHARE_DELETE,
		nil,
		windows.OPEN_EXISTING,
		windows.FILE_FLAG_BACKUP_SEMANTICS|windows.FILE_FLAG_OPEN_REPARSE_POINT,
		0,
	)
	if err != nil {
		return nil, err
	}
	defer windows.CloseHandle(h)

	var info windows.ByHandleFileInformation
	if err := windows.GetFileInformationByHandle(h, &info); err != nil {
		return nil, err
	}
	if info.FileAttributes&windows.FILE_ATTRIBUTE_DIRECTORY == 0 {
		return nil, fmt.Errorf("home directory %q is not a directory", dir)
	}
	surrogate, err := isNameSurrogateReparse(h, info.FileAttributes)
	if err != nil || surrogate {
		return nil, errSymlinkRejected
	}

	if elevated {
		sidStr, err := resolveWindowsOwnerSID(
			os.Getenv("MYNTRA_HOME_OWNER_SID"),
			windowsProcessIdentity,
		)
		if err != nil {
			return nil, err
		}
		expectedSID, err := windows.StringToSid(sidStr)
		if err != nil {
			return nil, err
		}
		if err := checkWindowsOwnerSecurity(h, expectedSID); err != nil {
			return nil, err
		}
	}

	root, err := os.OpenRoot(dir)
	if err != nil {
		return nil, err
	}
	dot, err := root.Open(".")
	if err != nil {
		_ = root.Close()
		return nil, err
	}
	var rootInfo windows.ByHandleFileInformation
	err = windows.GetFileInformationByHandle(windows.Handle(dot.Fd()), &rootInfo)
	_ = dot.Close()
	if err != nil {
		_ = root.Close()
		return nil, err
	}
	if rootInfo.VolumeSerialNumber != info.VolumeSerialNumber ||
		rootInfo.FileIndexHigh != info.FileIndexHigh ||
		rootInfo.FileIndexLow != info.FileIndexLow {
		_ = root.Close()
		return nil, fmt.Errorf("home directory %q changed during open", dir)
	}
	return root, nil
}

func checkReadFileFd(f *os.File) error {
	var info windows.ByHandleFileInformation
	h := windows.Handle(f.Fd())
	if err := windows.GetFileInformationByHandle(h, &info); err != nil {
		return err
	}
	if info.FileAttributes&windows.FILE_ATTRIBUTE_DIRECTORY != 0 {
		return fmt.Errorf("file %q is a directory", f.Name())
	}
	surrogate, err := isNameSurrogateReparse(h, info.FileAttributes)
	if err != nil || surrogate {
		return errSymlinkRejected
	}
	if info.NumberOfLinks != 1 {
		return errHardlinkRejected
	}
	return nil
}

func chownOpenFile(*os.File) error {
	return nil
}

func chownHomeDir(*os.Root, string) error {
	return nil
}
