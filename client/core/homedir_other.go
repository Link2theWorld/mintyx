//go:build android || ios || !(darwin || linux || windows)

package core

import "os"

func isProcessElevated() bool {
	return false
}

func openValidatedHomeRoot(dir string, _ bool) (*os.Root, error) {
	return os.OpenRoot(dir)
}

func checkReadFileFd(*os.File) error {
	return nil
}

func chownOpenFile(*os.File) error {
	return nil
}

func chownHomeDir(*os.Root, string) error {
	return nil
}
