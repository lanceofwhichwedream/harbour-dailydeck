package kagi

import (
	"strings"
	"testing"
)

func TestCleanText(t *testing.T) {
	in := "Authorities arrested a suspect [bbc.co.uk#1][theguardian.com#2] , and opened an inquiry [reuters.com#12].\n\nSecond paragraph [apnews.com#3] !"
	got := CleanText(in)
	want := "Authorities arrested a suspect, and opened an inquiry.\n\nSecond paragraph!"
	if got != want {
		t.Fatalf("CleanText:\n got: %q\nwant: %q", got, want)
	}
}

func TestFilterCatalogExcludesOnThisDay(t *testing.T) {
	entries := []CatalogEntry{
		{Name: "World", File: "world.json"},
		{Name: "OnThisDay", File: "onthisday.json"},
		{Name: "Australia | Victoria", File: "australia_|_victoria.json"},
		{Name: "World", File: "world.json"},
	}
	got := FilterCatalog(entries)
	if len(got) != 2 {
		t.Fatalf("expected 2 entries, got %d: %+v", len(got), got)
	}
	if got[1].File != "australia_|_victoria.json" {
		t.Fatalf("unexpected second entry: %+v", got[1])
	}
	u := CategoryURL(BaseURL, got[1].File)
	if u != "https://news.kagi.com/australia_%7C_victoria.json" {
		t.Fatalf("unexpected escaped URL: %s", u)
	}
}

func TestNormalizeEditionMixedTypesAndImage(t *testing.T) {
	payload := `{
		"category": "Technology",
		"timestamp": 1797846744,
		"clusters": [
			{
				"cluster_number": 1,
				"unique_domains": 14,
				"category": "Chips",
				"title": "Senate passes chip curbs [reuters.com#1]",
				"short_summary": "Lawmakers voted 70-30 [bbc.co.uk#1].",
				"talking_points": ["Point A [src.com#1]", "Point B"],
				"perspectives": [{"text": "Industry: Concerned about exports [ft.com#2]."}],
				"quote": "This protects security [ap.org#1].",
				"quote_author": "Sen. Smith",
				"quote_source_domain": "ap.org",
				"timeline": [{"date": "2026-12-20", "content": "Bill passed Senate [reuters.com#1]."}],
				"historical_background": "Prior rules began in 2022.",
				"did_you_know": "Semiconductor fabs cost $20B+.",
				"geopolitical_context": "Tensions rose in Asia.",
				"technical_details": ["Sub-3nm nodes", "HBM memory"],
				"scientific_significance": null,
				"primary_image": {"url": "https://kagiproxy.com/img/abc", "caption": "Fab floor", "credit": "REUTERS"},
				"articles": [
					{"title": "Chip bill passes", "link": "https://example.com/1", "domain": "example.com", "date": "2026-12-21"}
				]
			}
		]
	}`

	ed, err := NormalizeEdition("tech.json", []byte(payload), 1797850000)
	if err != nil {
		t.Fatalf("NormalizeEdition failed: %v", err)
	}
	if len(ed.Stories) != 1 {
		t.Fatalf("expected 1 story, got %d", len(ed.Stories))
	}
	st := ed.Stories[0]
	if st.Title != "Senate passes chip curbs" {
		t.Fatalf("unexpected title: %q", st.Title)
	}
	if st.PrimaryImage == nil || st.PrimaryImage.URL != "https://kagiproxy.com/img/abc" {
		t.Fatalf("unexpected primary image: %+v", st.PrimaryImage)
	}
	// All 8 deterministic sections should be populated.
	if len(st.Sections) != 8 {
		t.Fatalf("expected 8 sections, got %d: %+v", len(st.Sections), st.Sections)
	}
	ctxSec := st.Sections[6]
	if ctxSec.Title != "Context & Impact" || len(ctxSec.Items) != 3 {
		t.Fatalf("unexpected Context & Impact section: %+v", ctxSec)
	}
	if !strings.Contains(ctxSec.Items[1], "Sub-3nm nodes") {
		t.Fatalf("expected array item in Context & Impact: %+v", ctxSec.Items)
	}
}

func TestNormalizeEditionRejectsMissingClusters(t *testing.T) {
	_, err := NormalizeEdition("onthisday.json", []byte(`{"timestamp":123,"events":[]}`), 123)
	if err == nil {
		t.Fatal("expected error for missing clusters array")
	}
}
