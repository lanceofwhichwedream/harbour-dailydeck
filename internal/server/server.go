package server

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"
	"sync"
	"time"

	"dailydeck/internal/kagi"
	"dailydeck/internal/store"
)

const (
	DefaultCacheTTL = 30 * time.Minute
	UpstreamTimeout = 15 * time.Second
)

type Server struct {
	store      *store.Store
	baseURL    string
	httpClient *http.Client
	cacheTTL   time.Duration

	mu       sync.RWMutex
	memCache map[string]*kagi.NormalizedEdition

	activityCh chan struct{}
}

func New(st *store.Store, baseURL string) *Server {
	if baseURL == "" {
		baseURL = kagi.BaseURL
	}
	return &Server{
		store:      st,
		baseURL:    strings.TrimRight(baseURL, "/"),
		httpClient: &http.Client{Timeout: UpstreamTimeout},
		cacheTTL:   DefaultCacheTTL,
		memCache:   make(map[string]*kagi.NormalizedEdition),
		activityCh: make(chan struct{}, 1),
	}
}

func (s *Server) ActivityChan() <-chan struct{} {
	return s.activityCh
}

func (s *Server) touch() {
	select {
	case s.activityCh <- struct{}{}:
	default:
	}
}

func (s *Server) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/api/bootstrap", s.handleBootstrap)
	mux.HandleFunc("/api/feed", s.handleFeed)
	mux.HandleFunc("/api/catalog", s.handleCatalog)
	mux.HandleFunc("/api/categories", s.handleCategories)
	mux.HandleFunc("/api/read", s.handleRead)
	mux.HandleFunc("/api/saved", s.handleSaved)
	mux.HandleFunc("/api/settings", s.handleSettings)
	mux.HandleFunc("/api/cache/clear", s.handleCacheClear)
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		s.touch()
		w.Header().Set("Content-Type", "application/json; charset=utf-8")
		mux.ServeHTTP(w, r)
	})
}

func (s *Server) FetchFeed(ctx context.Context, file string, force bool) (*kagi.NormalizedEdition, error) {
	file = strings.TrimSpace(file)
	if !kagi.IsSupportedCategoryFile(file) {
		return nil, fmt.Errorf("unsupported category file: %s", file)
	}

	cached, err := s.getCachedEdition(file)
	if err != nil {
		return nil, err
	}

	now := time.Now().Unix()
	needFetch := force || cached == nil || (now-cached.FetchedAt) >= int64(s.cacheTTL.Seconds())

	var result *kagi.NormalizedEdition
	if needFetch {
		fresh, fetchErr := s.fetchUpstreamEdition(ctx, file, now)
		if fetchErr == nil {
			if cached != nil && fresh.EditionTimestamp > 0 && fresh.EditionTimestamp == cached.EditionTimestamp {
				updated := cloneEdition(cached)
				updated.FetchedAt = now
				_ = s.store.TouchEditionFetchedAt(file, now)
				s.putMemCache(updated)
				result = cloneEdition(updated)
			} else {
				_ = s.store.SaveEdition(fresh)
				s.putMemCache(fresh)
				result = cloneEdition(fresh)
			}
			result.Offline = false
			result.Error = ""
		} else if cached != nil {
			result = cloneEdition(cached)
			result.Offline = true
			result.Error = "Offline · showing cached edition"
		} else {
			return &kagi.NormalizedEdition{
				File:    file,
				Offline: true,
				Error:   "Unable to reach news.kagi.com — press 3 to retry",
				Stories: []kagi.NormalizedStory{},
			}, nil
		}
	} else {
		result = cloneEdition(cached)
		result.Offline = false
		result.Error = ""
	}

	if err := s.hydrateUserState(result); err != nil {
		return nil, err
	}
	return result, nil
}

func (s *Server) SyncCatalog(ctx context.Context, force bool) ([]store.CatalogItem, bool, error) {
	existing, err := s.store.GetCatalog()
	if err != nil {
		return nil, false, err
	}
	// Sync when forced or when only the 5 seeded defaults are present.
	if force || len(existing) <= len(store.DefaultCategories) {
		req, err := http.NewRequestWithContext(ctx, http.MethodGet, s.baseURL+"/kite.json", nil)
		if err == nil {
			resp, err := s.httpClient.Do(req)
			if err == nil {
				defer resp.Body.Close()
				if resp.StatusCode == http.StatusOK {
					body, readErr := io.ReadAll(io.LimitReader(resp.Body, 2<<20))
					if readErr == nil {
						var idx kagi.RawKiteIndex
						if json.Unmarshal(body, &idx) == nil && len(idx.Categories) > 0 {
							if err := s.store.ReplaceCatalog(idx.Categories); err != nil {
								return existing, false, err
							}
							updated, getErr := s.store.GetCatalog()
							return updated, false, getErr
						}
					}
				}
			}
		}
		return existing, true, nil
	}
	return existing, false, nil
}

func (s *Server) fetchUpstreamEdition(ctx context.Context, file string, now int64) (*kagi.NormalizedEdition, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, kagi.CategoryURL(s.baseURL, file), nil)
	if err != nil {
		return nil, err
	}
	resp, err := s.httpClient.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("upstream status %d", resp.StatusCode)
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, 8<<20))
	if err != nil {
		return nil, err
	}
	return kagi.NormalizeEdition(file, body, now)
}

func (s *Server) getCachedEdition(file string) (*kagi.NormalizedEdition, error) {
	s.mu.RLock()
	ed, ok := s.memCache[file]
	s.mu.RUnlock()
	if ok {
		return ed, nil
	}
	ed, err := s.store.GetEdition(file)
	if err != nil || ed == nil {
		return nil, err
	}
	s.putMemCache(ed)
	return ed, nil
}

func (s *Server) putMemCache(ed *kagi.NormalizedEdition) {
	s.mu.Lock()
	s.memCache[ed.File] = ed
	s.mu.Unlock()
}

func (s *Server) clearMemCache() {
	s.mu.Lock()
	s.memCache = make(map[string]*kagi.NormalizedEdition)
	s.mu.Unlock()
}

func (s *Server) hydrateUserState(ed *kagi.NormalizedEdition) error {
	readMap, err := s.store.GetReadMap(ed.File)
	if err != nil {
		return err
	}
	savedSet, err := s.store.GetSavedURLSet()
	if err != nil {
		return err
	}
	for i := range ed.Stories {
		ed.Stories[i].Read = readMap[ed.Stories[i].StoryKey]
		for j := range ed.Stories[i].Sources {
			ed.Stories[i].Sources[j].Saved = savedSet[ed.Stories[i].Sources[j].URL]
		}
	}
	return nil
}

func cloneEdition(src *kagi.NormalizedEdition) *kagi.NormalizedEdition {
	if src == nil {
		return nil
	}
	cp := *src
	cp.Stories = make([]kagi.NormalizedStory, len(src.Stories))
	for i, st := range src.Stories {
		stCp := st
		stCp.Sections = append([]kagi.StorySection(nil), st.Sections...)
		stCp.Sources = append([]kagi.StorySource(nil), st.Sources...)
		cp.Stories[i] = stCp
	}
	return &cp
}

func (s *Server) handleBootstrap(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		writeErr(w, http.StatusMethodNotAllowed, "method not allowed")
		return
	}
	cats, err := s.store.GetActiveCategories()
	if err != nil {
		writeErr(w, http.StatusInternalServerError, err.Error())
		return
	}
	cfg, err := s.store.GetSettings()
	if err != nil {
		writeErr(w, http.StatusInternalServerError, err.Error())
		return
	}
	saved, err := s.store.GetSavedLinks()
	if err != nil {
		writeErr(w, http.StatusInternalServerError, err.Error())
		return
	}

	activeFile := cfg.LastCategoryFile
	found := false
	for _, c := range cats {
		if c.File == activeFile {
			found = true
			break
		}
	}
	if !found && len(cats) > 0 {
		activeFile = cats[0].File
		if updatedCfg, err := s.store.UpdateSettings(map[string]string{"last_category_file": activeFile}); err == nil {
			cfg = updatedCfg
		}
	}

	ed, err := s.FetchFeed(r.Context(), activeFile, false)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, err.Error())
		return
	}

	writeJSON(w, http.StatusOK, map[string]any{
		"active_categories": cats,
		"settings":          cfg,
		"saved_count":       len(saved),
		"edition":           ed,
	})
}

func (s *Server) handleFeed(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		writeErr(w, http.StatusMethodNotAllowed, "method not allowed")
		return
	}
	file := strings.TrimSpace(r.URL.Query().Get("file"))
	if file == "" {
		cfg, _ := s.store.GetSettings()
		file = cfg.LastCategoryFile
	}
	force := r.URL.Query().Get("force") == "1"
	ed, err := s.FetchFeed(r.Context(), file, force)
	if err != nil {
		writeErr(w, http.StatusBadRequest, err.Error())
		return
	}
	_, _ = s.store.UpdateSettings(map[string]string{"last_category_file": file})
	writeJSON(w, http.StatusOK, ed)
}

func (s *Server) handleCatalog(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		writeErr(w, http.StatusMethodNotAllowed, "method not allowed")
		return
	}
	force := r.URL.Query().Get("force") == "1"
	items, offline, err := s.SyncCatalog(r.Context(), force)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"categories": items,
		"offline":    offline,
	})
}

func (s *Server) handleCategories(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPut && r.Method != http.MethodPost {
		writeErr(w, http.StatusMethodNotAllowed, "method not allowed")
		return
	}
	var body struct {
		Categories []kagi.CatalogEntry `json:"categories"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeErr(w, http.StatusBadRequest, "invalid json")
		return
	}
	lastFile, err := s.store.SetActiveCategories(body.Categories)
	if err != nil {
		writeErr(w, http.StatusBadRequest, err.Error())
		return
	}
	cats, err := s.store.GetActiveCategories()
	if err != nil {
		writeErr(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"active_categories":  cats,
		"last_category_file": lastFile,
	})
}

func (s *Server) handleRead(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeErr(w, http.StatusMethodNotAllowed, "method not allowed")
		return
	}
	var body struct {
		StoryKey     string `json:"story_key"`
		CategoryFile string `json:"category_file"`
		Read         bool   `json:"read"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil || body.StoryKey == "" {
		writeErr(w, http.StatusBadRequest, "story_key required")
		return
	}
	if err := s.store.SetStoryRead(body.StoryKey, body.CategoryFile, body.Read); err != nil {
		writeErr(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "read": body.Read})
}

func (s *Server) handleSaved(w http.ResponseWriter, r *http.Request) {
	switch r.Method {
	case http.MethodGet:
		links, err := s.store.GetSavedLinks()
		if err != nil {
			writeErr(w, http.StatusInternalServerError, err.Error())
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"links": links})
	case http.MethodPost:
		var link store.SavedLink
		if err := json.NewDecoder(r.Body).Decode(&link); err != nil || strings.TrimSpace(link.URL) == "" {
			writeErr(w, http.StatusBadRequest, "url required")
			return
		}
		if err := s.store.SaveLink(link); err != nil {
			writeErr(w, http.StatusInternalServerError, err.Error())
			return
		}
		links, _ := s.store.GetSavedLinks()
		writeJSON(w, http.StatusOK, map[string]any{"ok": true, "saved_count": len(links)})
	case http.MethodDelete:
		u := strings.TrimSpace(r.URL.Query().Get("url"))
		if u == "" {
			writeErr(w, http.StatusBadRequest, "url query param required")
			return
		}
		if err := s.store.DeleteSavedLink(u); err != nil {
			writeErr(w, http.StatusInternalServerError, err.Error())
			return
		}
		links, _ := s.store.GetSavedLinks()
		writeJSON(w, http.StatusOK, map[string]any{"ok": true, "saved_count": len(links)})
	default:
		writeErr(w, http.StatusMethodNotAllowed, "method not allowed")
	}
}

func (s *Server) handleSettings(w http.ResponseWriter, r *http.Request) {
	if r.Method == http.MethodGet {
		cfg, err := s.store.GetSettings()
		if err != nil {
			writeErr(w, http.StatusInternalServerError, err.Error())
			return
		}
		writeJSON(w, http.StatusOK, cfg)
		return
	}
	if r.Method != http.MethodPut && r.Method != http.MethodPost {
		writeErr(w, http.StatusMethodNotAllowed, "method not allowed")
		return
	}
	var raw map[string]any
	if err := json.NewDecoder(r.Body).Decode(&raw); err != nil {
		writeErr(w, http.StatusBadRequest, "invalid json")
		return
	}
	patch := make(map[string]string, len(raw))
	for k, v := range raw {
		switch tv := v.(type) {
		case string:
			patch[k] = tv
		case bool:
			if tv {
				patch[k] = "true"
			} else {
				patch[k] = "false"
			}
		}
	}
	cfg, err := s.store.UpdateSettings(patch)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, cfg)
}

func (s *Server) handleCacheClear(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeErr(w, http.StatusMethodNotAllowed, "method not allowed")
		return
	}
	if err := s.store.ClearEditions(); err != nil {
		writeErr(w, http.StatusInternalServerError, err.Error())
		return
	}
	s.clearMemCache()
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func writeErr(w http.ResponseWriter, status int, msg string) {
	writeJSON(w, status, map[string]string{"error": msg})
}
