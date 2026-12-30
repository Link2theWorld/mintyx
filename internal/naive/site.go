package naive

import (
	"bytes"
	"errors"
	"fmt"
	"html/template"
	"io/fs"
	"math/rand/v2"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"
)

// SiteDir is where the built-in website of Naive line lineID lives, inside Caddy's state directory.
func SiteDir(stateDir string, lineID int64) string {
	return filepath.Join(stateDir, "sites", ServerName(lineID))
}

// EnsureSite writes a small website of a few static pages into dir unless dir exists already:
// what is there may be the admin's own pages by now. Every site comes out different, in its words,
// layout, colours, file and class names, so that no one page tells Mintyx servers apart from
// others. The pages load nothing from anywhere else.
func EnsureSite(dir string, now time.Time) error {
	if _, err := os.Stat(dir); err == nil {
		return nil
	} else if !errors.Is(err, fs.ErrNotExist) {
		return err
	}
	parent := filepath.Dir(dir)
	if err := os.MkdirAll(parent, 0o700); err != nil {
		return err
	}
	tmp, err := os.MkdirTemp(parent, ".new-")
	if err != nil {
		return err
	}
	defer os.RemoveAll(tmp)
	files, changed, err := makeSite(rand.New(rand.NewPCG(rand.Uint64(), rand.Uint64())), now)
	if err != nil {
		return err
	}
	for name, body := range files {
		path := filepath.Join(tmp, filepath.FromSlash(name))
		if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
			return err
		}
		if err := os.WriteFile(path, body, 0o600); err != nil {
			return err
		}
		// Caddy sends this as Last-Modified; the minute the line was made would stand out.
		if err := os.Chtimes(path, changed, changed); err != nil {
			return err
		}
	}
	// Renamed into place whole, so a crash leaves no half-written site that is then kept.
	return os.Rename(tmp, dir)
}

type sitePost struct {
	Title, Path, Date string
	Paragraphs        []string
}

type sitePage struct {
	Name, Tagline, About, AboutPath, StylePath, Heading string
	Layout, Year                                        int
	// C names the CSS classes, each site its own way.
	C map[string]string
	// Posts are on every page's data; Post is set on a post's own page.
	Posts []sitePost
	Post  *sitePost
}

// makeSite returns the site's files by slash-separated name, and when it was last changed.
func makeSite(r *rand.Rand, now time.Time) (map[string][]byte, time.Time, error) {
	pick := func(from []string) string { return from[r.IntN(len(from))] }
	owner := pick(siteOwners)
	name := strings.NewReplacer("{owner}", owner, "{adj}", pick(siteAdjectives), "{noun}", pick(siteNouns)).Replace(pick(siteNames))
	page := sitePage{
		Name: name, Tagline: pick(siteTaglines), About: strings.ReplaceAll(pick(siteAbouts), "{owner}", owner),
		AboutPath: pick([]string{"about.html", "me.html", "hello.html", "colophon.html"}),
		StylePath: pick([]string{"style.css", "main.css", "site.css", "css/style.css", "assets/main.css"}),
		Heading:   pick([]string{"Recent notes", "Latest", "Journal", "Writing", "Entries", "From the notebook"}),
		Layout:    r.IntN(3), C: map[string]string{},
	}
	used := map[string]bool{}
	for _, role := range []string{"wrap", "head", "list", "item", "date", "side", "foot"} {
		c := ""
		for c == "" || used[c] {
			c = pick(siteSyllables) + pick(siteSyllables)
		}
		used[c] = true
		page.C[role] = c
	}

	folder := pick([]string{"notes", "posts", "journal", "entries", "log", "writing"})
	changed := now.Add(-time.Duration(5*24+r.IntN(40*24)) * time.Hour).Add(-time.Duration(r.IntN(3600)) * time.Second)
	at := changed
	page.Year = changed.Year()
	for _, i := range r.Perm(len(siteTopics))[:5+r.IntN(4)] {
		topic := siteTopics[i]
		title := pick(topic.titles)
		keep := r.Perm(len(topic.sentences))[:5+r.IntN(len(topic.sentences)-4)]
		slices.Sort(keep)
		cut := 2 + r.IntN(len(keep)-3)
		var paragraphs [2][]string
		for n, k := range keep {
			p := 0
			if n >= cut {
				p = 1
			}
			paragraphs[p] = append(paragraphs[p], topic.sentences[k])
		}
		page.Posts = append(page.Posts, sitePost{
			Title: title, Date: at.Format("2 January 2006"),
			Path:       folder + "/" + strings.ReplaceAll(strings.ToLower(title), " ", "-") + ".html",
			Paragraphs: []string{strings.Join(paragraphs[0], " "), strings.Join(paragraphs[1], " ")},
		})
		at = at.Add(-time.Duration(9*24+r.IntN(70*24)) * time.Hour)
	}

	files := map[string][]byte{}
	render := func(path, tmpl string, p sitePage) error {
		var b bytes.Buffer
		if err := siteTemplates.ExecuteTemplate(&b, tmpl, p); err != nil {
			return err
		}
		files[path] = b.Bytes()
		return nil
	}
	errs := []error{render("index.html", "index", page), render(page.AboutPath, "about", page)}
	for i := range page.Posts {
		p := page
		p.Post = &page.Posts[i]
		errs = append(errs, render(p.Post.Path, "post", p))
	}
	files[page.StylePath], files["favicon.svg"] = siteStyle(r, page)
	return files, changed, errors.Join(errs...)
}

// siteStyle returns the site's stylesheet and an icon in its colour.
func siteStyle(r *rand.Rand, p sitePage) (css, icon []byte) {
	hue := r.IntN(360)
	accent := fmt.Sprintf("hsl(%d %d%% %d%%)", hue, 30+r.IntN(35), 30+r.IntN(14))
	paper, ink := fmt.Sprintf("hsl(%d %d%% %d%%)", hue, 10+r.IntN(25), 95+r.IntN(4)), fmt.Sprintf("hsl(%d 12%% %d%%)", hue, 14+r.IntN(12))
	if r.IntN(4) == 0 {
		paper, ink = ink, paper
		accent = fmt.Sprintf("hsl(%d %d%% %d%%)", hue, 45+r.IntN(30), 66+r.IntN(12))
	}
	font := []string{
		"Georgia, 'Times New Roman', serif", "'Iowan Old Style', Palatino, serif", "system-ui, sans-serif",
		"'Helvetica Neue', Arial, sans-serif", "Verdana, Geneva, sans-serif", "Charter, Cambria, serif",
	}[r.IntN(6)]
	var b strings.Builder
	fmt.Fprintf(&b, "body{margin:0;background:%s;color:%s;font:%dpx/1.%d %s}\n", paper, ink, 16+r.IntN(4), 5+r.IntN(4), font)
	fmt.Fprintf(&b, "a{color:%s}\n", accent)
	fmt.Fprintf(&b, ".%s{max-width:%dpx;margin:0 auto;padding:%dpx 20px}\n", p.C["wrap"], 620+20*r.IntN(12), 28+4*r.IntN(10))
	fmt.Fprintf(&b, ".%s{margin-bottom:%dpx}\n.%s h1{margin:0;font-size:%d.%dem}\n", p.C["head"], 24+4*r.IntN(8), p.C["head"], 1+r.IntN(2), 5+r.IntN(4))
	fmt.Fprintf(&b, ".%s{list-style:none;margin:0;padding:0}\n", p.C["list"])
	if p.Layout == 2 {
		fmt.Fprintf(&b, ".%s{display:grid;grid-template-columns:repeat(auto-fill,minmax(240px,1fr));gap:%dpx}\n", p.C["list"], 16+2*r.IntN(8))
	}
	fmt.Fprintf(&b, ".%s{margin-bottom:%dpx}\n", p.C["item"], 18+2*r.IntN(10))
	fmt.Fprintf(&b, ".%s{font-size:.85em;opacity:.%d}\n", p.C["date"], 6+r.IntN(3))
	fmt.Fprintf(&b, ".%s{border-left:%dpx solid %s;padding-left:%dpx}\n", p.C["side"], 1+r.IntN(4), accent, 12+r.IntN(10))
	fmt.Fprintf(&b, ".%s{margin-top:%dpx;font-size:.85em}\n", p.C["foot"], 32+4*r.IntN(8))
	shape := []string{
		`<circle cx="16" cy="16" r="13" fill="%s"/>`, `<rect x="4" y="4" width="24" height="24" rx="6" fill="%s"/>`,
		`<path d="M16 3l13 25H3z" fill="%s"/>`, `<path d="M16 2l14 14-14 14L2 16z" fill="%s"/>`,
	}[r.IntN(4)]
	return []byte(b.String()), []byte(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">` + fmt.Sprintf(shape, accent) + "</svg>\n")
}

var siteTemplates = template.Must(template.New("").Parse(`
{{define "top"}}<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{{if .Post}}{{.Post.Title}} - {{end}}{{.Name}}</title>
<link rel="icon" href="/favicon.svg" type="image/svg+xml">
<link rel="stylesheet" href="/{{.StylePath}}">
</head>
<body>
<div class="{{index .C "wrap"}}">
<header class="{{index .C "head"}}">
<h1><a href="/">{{.Name}}</a></h1>
<p>{{.Tagline}}</p>
</header>
{{end}}
{{define "bottom"}}<footer class="{{index .C "foot"}}"><a href="/{{.AboutPath}}">About</a> &middot; {{.Year}} {{.Name}}</footer>
</div>
</body>
</html>
{{end}}
{{define "index"}}{{template "top" .}}{{if eq .Layout 1}}<aside class="{{index .C "side"}}"><p>{{.About}}</p></aside>
{{end}}<h2>{{.Heading}}</h2>
<ul class="{{index .C "list"}}">
{{$p := .}}{{range .Posts}}<li class="{{index $p.C "item"}}"><a href="/{{.Path}}">{{.Title}}</a>
<div class="{{index $p.C "date"}}">{{.Date}}</div>{{if ne $p.Layout 1}}
<p>{{index .Paragraphs 0}}</p>{{end}}</li>
{{end}}</ul>
{{template "bottom" .}}{{end}}
{{define "about"}}{{template "top" .}}<div class="{{index .C "side"}}"><p>{{.About}}</p></div>
{{template "bottom" .}}{{end}}
{{define "post"}}{{template "top" .}}<article>
<h2>{{.Post.Title}}</h2>
<div class="{{index .C "date"}}">{{.Post.Date}}</div>
{{range .Post.Paragraphs}}<p>{{.}}</p>
{{end}}</article>
{{template "bottom" .}}{{end}}
`))
