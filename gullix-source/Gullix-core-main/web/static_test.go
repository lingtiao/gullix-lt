package web

import (
	"io/fs"
	"strings"
	"testing"
)

func TestEmbeddedStaticAssetsAreSelfContained(t *testing.T) {
	assets := map[string][]string{
		"static/index.html": {"<script src=\"http", "<link rel=\"stylesheet\" href=\"http", "onclick=", "onsubmit=", "style=", "src=\"//"},
		"static/app.js":     {"//cdn", "onclick=", "onsubmit=", "style=", "document.write(", "eval("},
		"static/style.css":  {"@import", "http://", "https://", "url(//"},
	}
	for name, forbidden := range assets {
		data, err := fs.ReadFile(staticFiles, name)
		if err != nil {
			t.Fatalf("embedded asset %s missing: %v", name, err)
		}
		text := string(data)
		if name == "static/index.html" && (!strings.Contains(text, "Gullix") || !strings.Contains(text, "loginForm")) {
			t.Fatalf("index.html missing expected login/app structure")
		}
		if name == "static/app.js" && !strings.Contains(text, "/api/login") {
			t.Fatalf("app.js missing API wiring")
		}
		for _, needle := range forbidden {
			if strings.Contains(text, needle) {
				t.Fatalf("embedded asset %s contains forbidden inline/external reference %q", name, needle)
			}
		}
	}
}
