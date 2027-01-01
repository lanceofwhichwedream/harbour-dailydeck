package kagi

import (
	"encoding/json"
	"fmt"
	"net/url"
	"regexp"
	"strings"
)

const BaseURL = "https://news.kagi.com"

var (
	citationRe    = regexp.MustCompile(`\[[a-zA-Z0-9._-]+#\d+\]`)
	punctSpaceRe  = regexp.MustCompile(`[ \t]+([.,;:?!])`)
	multiSpaceRe  = regexp.MustCompile(`[ \t]{2,}`)
	trailingSpRe  = regexp.MustCompile(`[ \t]+\n`)
	leadingSpRe   = regexp.MustCompile(`\n[ \t]+`)
	multiNewlineR = regexp.MustCompile(`\n{3,}`)
)

// CleanText strips Kagi inline citation tags (e.g. [bbc.co.uk#1]) and fixes spacing
// while preserving intentional paragraph breaks.
func CleanText(s string) string {
	if s == "" {
		return ""
	}
	s = strings.ReplaceAll(s, "\r\n", "\n")
	s = citationRe.ReplaceAllString(s, "")
	s = punctSpaceRe.ReplaceAllString(s, "$1")
	s = multiSpaceRe.ReplaceAllString(s, " ")
	s = trailingSpRe.ReplaceAllString(s, "\n")
	s = leadingSpRe.ReplaceAllString(s, "\n")
	s = multiNewlineR.ReplaceAllString(s, "\n\n")
	return strings.TrimSpace(s)
}

// StoryKey returns a stable per-category identifier for read tracking.
func StoryKey(categoryFile, title string) string {
	return strings.TrimSpace(categoryFile) + "::" + strings.ToLower(strings.TrimSpace(title))
}

// CategoryURL builds a safely escaped URL for a Kagi News category JSON file.
func CategoryURL(baseURL, file string) string {
	return strings.TrimRight(baseURL, "/") + "/" + url.PathEscape(file)
}

// IsSupportedCategoryFile filters out non-cluster feeds like onthisday.json.
func IsSupportedCategoryFile(file string) bool {
	f := strings.ToLower(strings.TrimSpace(file))
	if f == "" || f == "onthisday.json" {
		return false
	}
	return strings.HasSuffix(f, ".json")
}

// RawKiteIndex matches https://news.kagi.com/kite.json.
type RawKiteIndex struct {
	Timestamp  int64            `json:"timestamp"`
	Categories []CatalogEntry   `json:"categories"`
}

type CatalogEntry struct {
	Name string `json:"name"`
	File string `json:"file"`
}

// FilterCatalog removes unsupported non-cluster feeds (e.g. onthisday.json).
func FilterCatalog(entries []CatalogEntry) []CatalogEntry {
	out := make([]CatalogEntry, 0, len(entries))
	seen := make(map[string]bool, len(entries))
	for _, e := range entries {
		name := strings.TrimSpace(e.Name)
		file := strings.TrimSpace(e.File)
		if !IsSupportedCategoryFile(file) || name == "" {
			continue
		}
		if seen[file] {
			continue
		}
		seen[file] = true
		out = append(out, CatalogEntry{
			Name: name,
			File: file,
		})
	}
	return out
}

// RawEdition matches a Kagi News category JSON file (e.g. world.json).
type RawEdition struct {
	Category  string       `json:"category"`
	Timestamp int64        `json:"timestamp"`
	Clusters  []RawCluster `json:"clusters"`
}

type RawCluster struct {
	ClusterNumber          int              `json:"cluster_number"`
	UniqueDomains          int              `json:"unique_domains"`
	NumberOfTitles         int              `json:"number_of_titles"`
	Category               string           `json:"category"`
	Title                  string           `json:"title"`
	ShortSummary           string           `json:"short_summary"`
	DidYouKnow             string           `json:"did_you_know"`
	TalkingPoints          []string         `json:"talking_points"`
	Quote                  string           `json:"quote"`
	QuoteAuthor            string           `json:"quote_author"`
	QuoteAttribution       string           `json:"quote_attribution"`
	QuoteSourceDomain      string           `json:"quote_source_domain"`
	Location               string           `json:"location"`
	Perspectives           []RawPerspective `json:"perspectives"`
	HistoricalBackground   string           `json:"historical_background"`
	Timeline               []RawTimeline    `json:"timeline"`
	GeopoliticalContext    json.RawMessage  `json:"geopolitical_context"`
	EconomicImplications   json.RawMessage  `json:"economic_implications"`
	HumanitarianImpact     json.RawMessage  `json:"humanitarian_impact"`
	FutureOutlook          json.RawMessage  `json:"future_outlook"`
	BusinessAngleText      json.RawMessage  `json:"business_angle_text"`
	ScientificSignificance json.RawMessage  `json:"scientific_significance"`
	TechnicalDetails       json.RawMessage  `json:"technical_details"`
	BusinessAnglePoints    json.RawMessage  `json:"business_angle_points"`
	IndustryImpact         json.RawMessage  `json:"industry_impact"`
	PrimaryImage           *RawImage        `json:"primary_image"`
	Articles               []RawArticle     `json:"articles"`
}

type RawPerspective struct {
	Text string `json:"text"`
}

type RawTimeline struct {
	Date    string `json:"date"`
	Content string `json:"content"`
}

type RawImage struct {
	URL     string `json:"url"`
	Caption string `json:"caption"`
	Credit  string `json:"credit"`
	Link    string `json:"link"`
}

type RawArticle struct {
	Title  string `json:"title"`
	Link   string `json:"link"`
	Domain string `json:"domain"`
	Date   string `json:"date"`
}

// Normalized types stored in SQLite and served to QML.
type NormalizedEdition struct {
	Category         string            `json:"category"`
	File             string            `json:"file"`
	EditionTimestamp int64             `json:"edition_timestamp"`
	FetchedAt        int64             `json:"fetched_at"`
	Offline          bool              `json:"offline"`
	Error            string            `json:"error,omitempty"`
	Stories          []NormalizedStory `json:"stories"`
}

type NormalizedStory struct {
	StoryKey     string         `json:"story_key"`
	Index        int            `json:"index"`
	Tag          string         `json:"tag"`
	Title        string         `json:"title"`
	Summary      string         `json:"summary"`
	Location     string         `json:"location,omitempty"`
	SourceCount  int            `json:"source_count"`
	PrimaryImage *StoryImage    `json:"primary_image,omitempty"`
	Sections     []StorySection `json:"sections"`
	Sources      []StorySource  `json:"sources"`
	Read         bool           `json:"read"`
}

type StoryImage struct {
	URL     string `json:"url"`
	Caption string `json:"caption,omitempty"`
	Credit  string `json:"credit,omitempty"`
}

type StorySection struct {
	Kind  string   `json:"kind"`  // "bullets", "paragraphs", "quote", "sources"
	Title string   `json:"title"` // e.g. "Talking Points", "Sources"
	Count int      `json:"count"`
	Items []string `json:"items,omitempty"`
	Meta  string   `json:"meta,omitempty"` // quote attribution
}

type StorySource struct {
	Title  string `json:"title"`
	URL    string `json:"url"`
	Domain string `json:"domain"`
	Date   string `json:"date,omitempty"`
	Saved  bool   `json:"saved"`
}

// decodeStringOrSlice handles Kagi fields that can be string, []string, or null.
func decodeStringOrSlice(raw json.RawMessage) (string, []string) {
	trimmed := strings.TrimSpace(string(raw))
	if trimmed == "" || trimmed == "null" {
		return "", nil
	}
	var s string
	if err := json.Unmarshal(raw, &s); err == nil {
		return CleanText(s), nil
	}
	var arr []string
	if err := json.Unmarshal(raw, &arr); err == nil {
		out := make([]string, 0, len(arr))
		for _, item := range arr {
			if c := CleanText(item); c != "" {
				out = append(out, c)
			}
		}
		return "", out
	}
	return "", nil
}

// NormalizeEdition parses a raw Kagi category JSON payload into slim, clean structs.
func NormalizeEdition(file string, rawBytes []byte, fetchedAt int64) (*NormalizedEdition, error) {
	var raw RawEdition
	if err := json.Unmarshal(rawBytes, &raw); err != nil {
		return nil, fmt.Errorf("parse kagi edition %s: %w", file, err)
	}
	if raw.Clusters == nil {
		return nil, fmt.Errorf("edition %s has no clusters array", file)
	}

	ed := &NormalizedEdition{
		Category:         strings.TrimSpace(raw.Category),
		File:             file,
		EditionTimestamp: raw.Timestamp,
		FetchedAt:        fetchedAt,
		Stories:          make([]NormalizedStory, 0, len(raw.Clusters)),
	}

	for _, c := range raw.Clusters {
		title := CleanText(c.Title)
		if title == "" {
			continue
		}
		sourceCount := c.UniqueDomains
		if sourceCount == 0 {
			sourceCount = len(c.Articles)
		}

		story := NormalizedStory{
			StoryKey:    StoryKey(file, title),
			Index:       len(ed.Stories) + 1,
			Tag:         strings.TrimSpace(c.Category),
			Title:       title,
			Summary:     CleanText(c.ShortSummary),
			Location:    strings.TrimSpace(c.Location),
			SourceCount: sourceCount,
			Sections:    make([]StorySection, 0, 8),
			Sources:     make([]StorySource, 0, len(c.Articles)),
		}

		if c.PrimaryImage != nil && strings.TrimSpace(c.PrimaryImage.URL) != "" {
			story.PrimaryImage = &StoryImage{
				URL:     strings.TrimSpace(c.PrimaryImage.URL),
				Caption: CleanText(c.PrimaryImage.Caption),
				Credit:  strings.TrimSpace(c.PrimaryImage.Credit),
			}
		}

		// 1. Talking Points
		if tp := cleanList(c.TalkingPoints); len(tp) > 0 {
			story.Sections = append(story.Sections, StorySection{
				Kind:  "bullets",
				Title: "Talking Points",
				Count: len(tp),
				Items: tp,
			})
		}

		// 2. Perspectives
		if len(c.Perspectives) > 0 {
			items := make([]string, 0, len(c.Perspectives))
			for _, p := range c.Perspectives {
				if t := CleanText(p.Text); t != "" {
					items = append(items, t)
				}
			}
			if len(items) > 0 {
				story.Sections = append(story.Sections, StorySection{
					Kind:  "bullets",
					Title: "Perspectives",
					Count: len(items),
					Items: items,
				})
			}
		}

		// 3. Quote
		if q := CleanText(c.Quote); q != "" {
			metaParts := make([]string, 0, 2)
			if a := CleanText(c.QuoteAuthor); a != "" {
				metaParts = append(metaParts, a)
			} else if attr := CleanText(c.QuoteAttribution); attr != "" {
				metaParts = append(metaParts, attr)
			}
			if d := strings.TrimSpace(c.QuoteSourceDomain); d != "" {
				metaParts = append(metaParts, d)
			}
			story.Sections = append(story.Sections, StorySection{
				Kind:  "quote",
				Title: "Quote",
				Count: 1,
				Items: []string{q},
				Meta:  strings.Join(metaParts, " · "),
			})
		}

		// 4. Timeline
		if len(c.Timeline) > 0 {
			items := make([]string, 0, len(c.Timeline))
			for _, t := range c.Timeline {
				content := CleanText(t.Content)
				if content == "" {
					continue
				}
				date := strings.TrimSpace(t.Date)
				if date != "" {
					items = append(items, date+" — "+content)
				} else {
					items = append(items, content)
				}
			}
			if len(items) > 0 {
				story.Sections = append(story.Sections, StorySection{
					Kind:  "bullets",
					Title: "Timeline",
					Count: len(items),
					Items: items,
				})
			}
		}

		// 5. Historical Background
		if hb := CleanText(c.HistoricalBackground); hb != "" {
			story.Sections = append(story.Sections, StorySection{
				Kind:  "paragraphs",
				Title: "Historical Background",
				Count: 1,
				Items: []string{hb},
			})
		}

		// 6. Did You Know
		if dyk := CleanText(c.DidYouKnow); dyk != "" {
			story.Sections = append(story.Sections, StorySection{
				Kind:  "paragraphs",
				Title: "Did You Know",
				Count: 1,
				Items: []string{dyk},
			})
		}

		// 7. Context & Impact (mixed string / []string fields)
		contextSpecs := []struct {
			label string
			raw   json.RawMessage
		}{
			{"Geopolitical Context", c.GeopoliticalContext},
			{"Economic Implications", c.EconomicImplications},
			{"Humanitarian Impact", c.HumanitarianImpact},
			{"Future Outlook", c.FutureOutlook},
			{"Business Angle", c.BusinessAngleText},
			{"Business Angle", c.BusinessAnglePoints},
			{"Scientific Significance", c.ScientificSignificance},
			{"Technical Details", c.TechnicalDetails},
			{"Industry Impact", c.IndustryImpact},
		}
		var ctxItems []string
		for _, spec := range contextSpecs {
			s, arr := decodeStringOrSlice(spec.raw)
			if s != "" {
				ctxItems = append(ctxItems, spec.label+": "+s)
			}
			for _, item := range arr {
				ctxItems = append(ctxItems, spec.label+": "+item)
			}
		}
		if len(ctxItems) > 0 {
			story.Sections = append(story.Sections, StorySection{
				Kind:  "bullets",
				Title: "Context & Impact",
				Count: len(ctxItems),
				Items: ctxItems,
			})
		}

		// 8. Sources
		for _, a := range c.Articles {
			link := strings.TrimSpace(a.Link)
			aTitle := CleanText(a.Title)
			if link == "" || aTitle == "" {
				continue
			}
			domain := strings.TrimSpace(a.Domain)
			if domain == "" {
				if u, err := url.Parse(link); err == nil {
					domain = strings.TrimPrefix(u.Hostname(), "www.")
				}
			}
			story.Sources = append(story.Sources, StorySource{
				Title:  aTitle,
				URL:    link,
				Domain: domain,
				Date:   strings.TrimSpace(a.Date),
			})
		}
		if len(story.Sources) > 0 {
			story.Sections = append(story.Sections, StorySection{
				Kind:  "sources",
				Title: "Sources",
				Count: len(story.Sources),
			})
		}

		ed.Stories = append(ed.Stories, story)
	}

	return ed, nil
}

func cleanList(in []string) []string {
	out := make([]string, 0, len(in))
	for _, s := range in {
		if c := CleanText(s); c != "" {
			out = append(out, c)
		}
	}
	return out
}
