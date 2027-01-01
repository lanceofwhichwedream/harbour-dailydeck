package server

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"sync"
	"sync/atomic"
	"testing"

	"dailydeck/internal/kagi"
	"dailydeck/internal/store"
)

func TestServerFeedCacheOfflineAndAPI(t *testing.T) {
	upstreamOnline := true
	upstream := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if !upstreamOnline {
			w.WriteHeader(http.StatusServiceUnavailable)
			return
		}
		switch r.URL.Path {
		case "/kite.json":
			_, _ = w.Write([]byte(`{"timestamp":100,"categories":[{"name":"World","file":"world.json"},{"name":"OnThisDay","file":"onthisday.json"},{"name":"Tech","file":"tech.json"}]}`))
		case "/world.json":
			_, _ = w.Write([]byte(`{"category":"World","timestamp":200,"clusters":[{"cluster_number":1,"unique_domains":5,"category":"News","title":"Headline One","short_summary":"Summary [bbc.co.uk#1].","articles":[{"title":"Src 1","link":"https://bbc.co.uk/1","domain":"bbc.co.uk"}]}]}`))
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	}))
	defer upstream.Close()

	st, err := store.Open(":memory:")
	if err != nil {
		t.Fatalf("open store: %v", err)
	}
	defer st.Close()

	srv := New(st, upstream.URL)
	h := srv.Handler()

	// 1. Bootstrap fetches world.json online.
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/api/bootstrap", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("bootstrap status=%d body=%s", rec.Code, rec.Body.String())
	}
	var boot struct {
		Edition kagi.NormalizedEdition `json:"edition"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &boot); err != nil {
		t.Fatalf("unmarshal bootstrap: %v", err)
	}
	if len(boot.Edition.Stories) != 1 || boot.Edition.Offline {
		t.Fatalf("unexpected bootstrap edition: %+v", boot.Edition)
	}

	// 2. Mark story read + save source link.
	readBody, _ := json.Marshal(map[string]any{
		"story_key":     boot.Edition.Stories[0].StoryKey,
		"category_file": "world.json",
		"read":          true,
	})
	rec = httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/api/read", bytes.NewReader(readBody)))
	if rec.Code != http.StatusOK {
		t.Fatalf("read status=%d", rec.Code)
	}

	saveBody, _ := json.Marshal(map[string]any{
		"url":         "https://bbc.co.uk/1",
		"title":       "Src 1",
		"domain":      "bbc.co.uk",
		"story_title": "Headline One",
	})
	rec = httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/api/saved", bytes.NewReader(saveBody)))
	if rec.Code != http.StatusOK {
		t.Fatalf("saved status=%d", rec.Code)
	}

	// 3. Upstream goes offline; force refresh falls back cleanly to cached edition with hydrated read/saved flags.
	upstreamOnline = false
	rec = httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/api/feed?file=world.json&force=1", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("offline feed status=%d", rec.Code)
	}
	var offlineEd kagi.NormalizedEdition
	if err := json.Unmarshal(rec.Body.Bytes(), &offlineEd); err != nil {
		t.Fatalf("unmarshal offline feed: %v", err)
	}
	if !offlineEd.Offline || len(offlineEd.Stories) != 1 || !offlineEd.Stories[0].Read || !offlineEd.Stories[0].Sources[0].Saved {
		t.Fatalf("unexpected offline hydrated edition: %+v", offlineEd)
	}

	// 4. Catalog filters out onthisday.json.
	upstreamOnline = true
	rec = httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/api/catalog?force=1", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("catalog status=%d", rec.Code)
	}
	var catResp struct {
		Categories []store.CatalogItem `json:"categories"`
	}
	_ = json.Unmarshal(rec.Body.Bytes(), &catResp)
	if len(catResp.Categories) != 2 {
		t.Fatalf("expected 2 filtered categories, got %d: %+v", len(catResp.Categories), catResp.Categories)
	}
}

func TestFetchFeedConcurrentNoRaceAndZeroTimestampRefresh(t *testing.T) {
	var version atomic.Int32
	version.Store(1)

	upstream := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/world.json":
			_, _ = w.Write([]byte(`{"category":"World","timestamp":200,"clusters":[{"cluster_number":1,"title":"Headline One","short_summary":"Summary"}]}`))
		case "/zero.json":
			if version.Load() == 1 {
				_, _ = w.Write([]byte(`{"category":"Zero","timestamp":0,"clusters":[{"cluster_number":1,"title":"Old Zero","short_summary":"Old"}]}`))
			} else {
				_, _ = w.Write([]byte(`{"category":"Zero","timestamp":0,"clusters":[{"cluster_number":1,"title":"New Zero","short_summary":"New"}]}`))
			}
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	}))
	defer upstream.Close()

	st, err := store.Open(":memory:")
	if err != nil {
		t.Fatalf("open store: %v", err)
	}
	defer st.Close()

	srv := New(st, upstream.URL)

	// Prime cache with whitespace-padded filename to verify trimming.
	ed, err := srv.FetchFeed(context.Background(), " world.json ", false)
	if err != nil || ed.File != "world.json" || len(ed.Stories) != 1 {
		t.Fatalf("unexpected primed edition: %+v (err=%v)", ed, err)
	}

	// Concurrent force-refreshes with matching EditionTimestamp must be race-free under -race.
	var wg sync.WaitGroup
	for i := 0; i < 12; i++ {
		wg.Add(1)
		go func(idx int) {
			defer wg.Done()
			if _, err := srv.FetchFeed(context.Background(), "world.json", idx%2 == 0); err != nil {
				t.Errorf("concurrent FetchFeed failed: %v", err)
			}
		}(i)
	}
	wg.Wait()

	// Missing/zero edition timestamps must not keep stale content on force refresh.
	ed1, err := srv.FetchFeed(context.Background(), "zero.json", false)
	if err != nil || len(ed1.Stories) != 1 || ed1.Stories[0].Title != "Old Zero" {
		t.Fatalf("unexpected first zero-ts edition: %+v (err=%v)", ed1, err)
	}
	version.Store(2)
	ed2, err := srv.FetchFeed(context.Background(), "zero.json", true)
	if err != nil || len(ed2.Stories) != 1 || ed2.Stories[0].Title != "New Zero" {
		t.Fatalf("expected refreshed zero-ts edition, got: %+v (err=%v)", ed2, err)
	}
}
