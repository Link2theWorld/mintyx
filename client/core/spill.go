package core

import (
	"io"
	"path/filepath"

	"github.com/metacubex/mihomo/constant"
)

// Android copies a reply into the Java heap three times and the desktop IPC
// frame stops at maxIPCFrameSize. The directory name is mirrored in Dart.
const (
	responseSpillThreshold = 1 << 20
	spilledResponseDirName = "responses"
)

var spillThreshold = responseSpillThreshold

func spilledResponseDir() string {
	return filepath.Join(constant.Path.HomeDir(), spilledResponseDirName)
}

func spillResponse(id string, data []byte) []byte {
	if len(data) <= spillThreshold {
		return data
	}
	path, err := writeSpilledResponse(data)
	if err != nil {
		logError("spill response %s: %v", id, err)
		return data
	}
	return encodeResponse(MethodResponse{ID: id, File: path})
}

func writeSpilledResponse(data []byte) (string, error) {
	return createHomeTempFile(spilledResponseDirName, "", ".json", 0o600, func(w io.Writer) error {
		_, err := w.Write(data)
		return err
	})
}

func clearSpilledResponses() {
	_ = clearHomeDirEntries(spilledResponseDirName)
}
