package store

import (
	"testing"

	"dailydeck/internal/kagi"
)

func TestStoreDefaultsAndOperations(t *testing.T) {
	st, err := Open(":memory:")
	if err != nil {
		t.Fatalf("Open failed: %v", err)
	}
	defer st.Close()

	cats, err := st.GetActiveCategories()
	if err != nil || len(cats) != 5 {
		t.Fatalf("expected 5 default active categories, got %d (err=%v)", len(cats), err)
	}

	// Reject empty active categories.
	if _, err := st.SetActiveCategories(nil); err == nil {
		t.Fatal("expected error on empty active categories")
	}

	// Removing last_category_file ("world.json") should fall back to first active category ("tech.json").
	last, err := st.SetActiveCategories([]kagi.CatalogEntry{
		{Name: "Technology", File: "tech.json"},
		{Name: "Science", File: "science.json"},
	})
	if err != nil {
		t.Fatalf("SetActiveCategories failed: %v", err)
	}
	if last != "tech.json" {
		t.Fatalf("expected fallback to tech.json, got %q", last)
	}

	// Idempotent saved links.
	link := SavedLink{
		URL:        "https://bbc.co.uk/news/1",
		Title:      "Test Article",
		Domain:     "bbc.co.uk",
		StoryTitle: "Test Story",
	}
	if err := st.SaveLink(link); err != nil {
		t.Fatalf("SaveLink 1 failed: %v", err)
	}
	if err := st.SaveLink(link); err != nil {
		t.Fatalf("SaveLink duplicate should be idempotent, got: %v", err)
	}
	links, err := st.GetSavedLinks()
	if err != nil || len(links) != 1 {
		t.Fatalf("expected 1 saved link, got %d (err=%v)", len(links), err)
	}

	// Per-category read state.
	k1 := kagi.StoryKey("world.json", "Same Headline")
	k2 := kagi.StoryKey("usa.json", "Same Headline")
	if err := st.SetStoryRead(k1, "world.json", true); err != nil {
		t.Fatalf("SetStoryRead failed: %v", err)
	}
	rmWorld, _ := st.GetReadMap("world.json")
	rmUSA, _ := st.GetReadMap("usa.json")
	if !rmWorld[k1] || rmUSA[k2] {
		t.Fatalf("expected per-category read isolation: world=%v usa=%v", rmWorld, rmUSA)
	}

	// Whitespace-padded duplicate catalog entries must not violate PRIMARY KEY constraint.
	err = st.ReplaceCatalog([]kagi.CatalogEntry{
		{Name: "World", File: "world.json"},
		{Name: "World", File: " world.json "},
		{Name: "Tech", File: "tech.json"},
	})
	if err != nil {
		t.Fatalf("ReplaceCatalog with whitespace duplicates failed: %v", err)
	}
	cat, err := st.GetCatalog()
	if err != nil || len(cat) != 2 {
		t.Fatalf("expected 2 catalog items, got %d (err=%v)", len(cat), err)
	}
}
