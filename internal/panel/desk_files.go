package panel

import (
	"context"
	"errors"
	"io"
	"io/fs"
	"mime"
	"net/http"
	"path"
	"strings"
	"sync"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostfiles"
)

const (
	// maxTextBody fits the largest text with every byte of it written as \u0001.
	maxTextBody = 6*hostfiles.MaxText + maxBodyBytes
	// fileStall is how long a transfer may stand still before it is given up; the HTTP server
	// itself waits forever.
	fileStall = 2 * time.Minute
	// fileStallStep is how often a moving transfer has its deadline pushed along.
	fileStallStep = 5 * time.Second
)

var errClosing = errors.New("the panel is shutting down")

func (s *Server) fileRoutes(m *http.ServeMux) {
	for pattern, h := range map[string]http.HandlerFunc{
		"GET /api/files":         s.listFiles,
		"DELETE /api/files":      s.deleteFile,
		"GET /api/files/text":    s.getFileText,
		"PUT /api/files/text":    s.putFileText,
		"GET /api/files/content": s.downloadFile,
		"PUT /api/files/content": s.uploadFile,
		"POST /api/files/folder": s.postFolder,
		"POST /api/files/move":   s.moveFile,
	} {
		m.HandleFunc(pattern, s.authed(func(w http.ResponseWriter, r *http.Request) {
			if s.mayWrite(w, r) {
				h(w, r)
			}
		}))
	}
}

type fileEntryDTO struct {
	Name       string    `json:"name"`
	Kind       string    `json:"kind"`
	Size       int64     `json:"size"`
	Mode       string    `json:"mode"`
	Owner      string    `json:"owner"`
	ModifiedAt time.Time `json:"modifiedAt"`
	Target     string    `json:"target"`
	TargetKind string    `json:"targetKind"`
}

// filePath reads a path of the request; when it is no path the 400 is already written.
func (s *Server) filePath(w http.ResponseWriter, field, value string) (string, bool) {
	p, err := hostfiles.Clean(field, value)
	if err != nil {
		s.writeFileFail(w, err)
		return "", false
	}
	return p, true
}

func (s *Server) listFiles(w http.ResponseWriter, r *http.Request) {
	p, ok := s.filePath(w, "path", r.URL.Query().Get("path"))
	if !ok {
		return
	}
	found, more, err := s.files.List(p)
	if err != nil {
		s.writeFileFail(w, err)
		return
	}
	entries := make([]fileEntryDTO, 0, len(found))
	for _, e := range found {
		entries = append(entries, fileEntryDTO(e))
	}
	var free *uint64
	if n, ok := s.files.Free(p); ok {
		free = &n
	}
	writeJSON(w, http.StatusOK, map[string]any{"path": hostfiles.Escape(p), "entries": entries, "truncated": more, "free": free})
}

func (s *Server) getFileText(w http.ResponseWriter, r *http.Request) {
	p, ok := s.filePath(w, "path", r.URL.Query().Get("path"))
	if !ok {
		return
	}
	text, revision, err := s.files.Text(p)
	if err != nil {
		s.writeFileFail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"text": text, "revision": revision})
}

func (s *Server) putFileText(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Path     string `json:"path"`
		Text     string `json:"text"`
		Revision string `json:"revision"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	p, ok := s.filePath(w, "path", req.Path)
	if !ok {
		return
	}
	revision, err := s.files.Save(p, req.Text, req.Revision)
	if err != nil {
		s.writeFileFail(w, err)
		return
	}
	s.audit(r, "file.save", hostfiles.Escape(p), "")
	writeJSON(w, http.StatusOK, map[string]any{"revision": revision})
}

func (s *Server) downloadFile(w http.ResponseWriter, r *http.Request) {
	p, ok := s.filePath(w, "path", r.URL.Query().Get("path"))
	if !ok {
		return
	}
	c, err := s.files.Open(p)
	if err != nil {
		s.writeFileFail(w, err)
		return
	}
	defer c.Close()
	s.audit(r, "file.download", hostfiles.Escape(p), "")
	h := w.Header()
	// Never the file's own type: a page from the server's disk must not run as one of the panel's.
	h.Set("Content-Type", "application/octet-stream")
	h.Set("Content-Disposition", mime.FormatMediaType("attachment", map[string]string{"filename": strings.ToValidUTF8(path.Base(p), "\uFFFD")}))
	rc := http.NewResponseController(w)
	defer rc.SetWriteDeadline(time.Time{})
	http.ServeContent(w, r, "", c.ModifiedAt, &pacedFile{ReadSeeker: c, extend: rc.SetWriteDeadline})
}

// pacedFile pushes the write deadline along each time the file is read, which is after what was
// read before has gone out.
type pacedFile struct {
	io.ReadSeeker
	extend func(time.Time) error
	last   time.Time
}

func (f *pacedFile) Read(b []byte) (int, error) {
	if now := time.Now(); now.Sub(f.last) >= fileStallStep {
		f.last = now
		_ = f.extend(now.Add(fileStall))
	}
	return f.ReadSeeker.Read(b)
}

func (s *Server) uploadFile(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	p, ok := s.filePath(w, "path", q.Get("path"))
	if !ok {
		return
	}
	if r.ContentLength > hostfiles.MaxUpload {
		writeErr(w, http.StatusBadRequest, codeInvalid, "a file may be at most 2 GiB", "size")
		return
	}
	body := &pacedBody{body: r.Body, extend: http.NewResponseController(w).SetReadDeadline}
	// A stop of the panel waits only seconds for its requests, and what it cuts off would leave the
	// half file behind.
	stop := context.AfterFunc(s.life, body.close)
	err := s.files.Upload(p, body, r.ContentLength, q.Get("overwrite") == "1")
	stop()
	body.done()
	var tooLarge *http.MaxBytesError
	switch {
	case err == nil:
	case errors.As(body.err, &tooLarge):
		writeErr(w, http.StatusBadRequest, codeInvalid, "a file may be at most 2 GiB", "size")
		return
	case body.err != nil:
		writeErr(w, http.StatusBadRequest, codeInvalid, "the upload broke off", "")
		return
	default:
		s.writeFileFail(w, err)
		return
	}
	s.audit(r, "file.upload", hostfiles.Escape(p), "")
	w.WriteHeader(http.StatusCreated)
}

// pacedBody is a request body whose read deadline moves along with it.
type pacedBody struct {
	body   io.Reader
	extend func(time.Time) error
	// err is why reading stopped, nil at the end of the body.
	err error

	mu     sync.Mutex
	closed bool
	last   time.Time
}

func (b *pacedBody) Read(p []byte) (int, error) {
	b.mu.Lock()
	if b.closed {
		b.mu.Unlock()
		b.err = errClosing
		return 0, errClosing
	}
	if now := time.Now(); now.Sub(b.last) >= fileStallStep {
		b.last = now
		_ = b.extend(now.Add(fileStall))
	}
	b.mu.Unlock()
	n, err := b.body.Read(p)
	if err == io.EOF {
		b.done() // the file may take longer than the deadline to reach the disk
	} else if err != nil {
		b.err = err
	}
	return n, err
}

// close ends the read in progress and any after it.
func (b *pacedBody) close() {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.closed = true
	_ = b.extend(time.Now())
}

// done takes the deadline off the connection, which may serve further requests.
func (b *pacedBody) done() {
	b.mu.Lock()
	defer b.mu.Unlock()
	_ = b.extend(time.Time{})
}

func (s *Server) postFolder(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Path string `json:"path"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	p, ok := s.filePath(w, "path", req.Path)
	if !ok {
		return
	}
	if err := s.files.Folder(p); err != nil {
		s.writeFileFail(w, err)
		return
	}
	s.audit(r, "file.folder", hostfiles.Escape(p), "")
	w.WriteHeader(http.StatusCreated)
}

func (s *Server) moveFile(w http.ResponseWriter, r *http.Request) {
	var req struct {
		From string `json:"from"`
		To   string `json:"to"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	from, ok := s.filePath(w, "from", req.From)
	if !ok {
		return
	}
	to, ok := s.filePath(w, "to", req.To)
	if !ok {
		return
	}
	// Under s.life, not the request: a copy to another disk goes on when the window is closed.
	if err := s.files.Move(s.life, from, to); err != nil {
		s.auditPartial(r, err, "file.move.fail", from, hostfiles.Escape(to))
		s.writeFileFail(w, err)
		return
	}
	s.audit(r, "file.move", hostfiles.Escape(from), hostfiles.Escape(to))
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) deleteFile(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	p, ok := s.filePath(w, "path", q.Get("path"))
	if !ok {
		return
	}
	if err := s.files.Remove(p, q.Get("recursive") == "1"); err != nil {
		s.auditPartial(r, err, "file.delete.fail", p, "")
		s.writeFileFail(w, err)
		return
	}
	s.audit(r, "file.delete", hostfiles.Escape(p), "")
	w.WriteHeader(http.StatusNoContent)
}

// auditPartial records a removal that failed after it may have removed something.
func (s *Server) auditPartial(r *http.Request, err error, action, p, detail string) {
	if errors.Is(err, hostfiles.ErrPartial) {
		s.audit(r, action, hostfiles.Escape(p), detail)
	}
}

func (s *Server) writeFileFail(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, hostfiles.ErrProtected):
		writeErr(w, http.StatusForbidden, codeForbidden, "the system or the panel needs this; it stays as it is", "path")
	case errors.Is(err, hostfiles.ErrDenied):
		writeErr(w, http.StatusForbidden, codeForbidden, "the system refuses this: a read-only disk or a locked file", "denied")
	case errors.Is(err, hostfiles.ErrRevision):
		writeErr(w, http.StatusConflict, codeConflict, "the file was changed elsewhere", "revision")
	case errors.Is(err, hostfiles.ErrNotEmpty):
		writeErr(w, http.StatusConflict, codeConflict, "the folder is not empty", "notEmpty")
	case errors.Is(err, hostfiles.ErrSpace):
		writeErr(w, http.StatusConflict, codeConflict, "no space left on the disk", "space")
	case errors.Is(err, fs.ErrExist):
		writeErr(w, http.StatusConflict, codeConflict, "the name is already taken", "exists")
	case errors.Is(err, fs.ErrNotExist):
		writeErr(w, http.StatusNotFound, codeNotFound, "not found", "")
	default:
		s.writeToolFail(w, err)
	}
}
