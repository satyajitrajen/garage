package api

import (
	"net/http"
	"os"
	"path"
	"path/filepath"
	"strings"
)

// siteHandler serves the public website (backend/site, built with Vite) from
// dir for every path outside /api. Real files (JS, CSS, images) are served
// as-is; /privacy, /terms, etc. get their prerendered <path>.html, and unknown
// paths get 404.html with a 404 status. A build without those files falls
// back to index.html for the React router. Returns nil when dir is empty or missing, so the
// API runs on its own in development and tests.
func siteHandler(dir string) http.Handler {
	if dir == "" {
		return nil
	}
	index := filepath.Join(dir, "index.html")
	if _, err := os.Stat(index); err != nil {
		return nil
	}
	files := http.FileServer(http.Dir(dir))
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		clean := path.Clean("/" + r.URL.Path)
		if clean != "/" {
			if info, err := os.Stat(filepath.Join(dir, filepath.FromSlash(clean))); err == nil && !info.IsDir() {
				// Vite fingerprints everything under /assets: cache forever.
				if strings.HasPrefix(clean, "/assets/") {
					w.Header().Set("Cache-Control", "public, max-age=31536000, immutable")
				}
				files.ServeHTTP(w, r)
				return
			}
		}
		// A missing file (anything with an extension, e.g. an old asset hash)
		// is a real 404; extensionless paths are app routes.
		if path.Ext(clean) != "" {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Cache-Control", "no-cache")
		if clean == "/" {
			http.ServeFile(w, r, index)
			return
		}
		page := filepath.Join(dir, filepath.FromSlash(clean)+".html")
		if info, err := os.Stat(page); err == nil && !info.IsDir() {
			http.ServeFile(w, r, page)
			return
		}
		if body, err := os.ReadFile(filepath.Join(dir, "404.html")); err == nil {
			w.Header().Set("Content-Type", "text/html; charset=utf-8")
			w.WriteHeader(http.StatusNotFound)
			_, _ = w.Write(body)
			return
		}
		http.ServeFile(w, r, index)
	})
}
