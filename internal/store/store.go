package store

import (
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"time"

	"dailydeck/internal/kagi"
	_ "modernc.org/sqlite"
)

var DefaultCategories = []kagi.CatalogEntry{
	{Name: "World", File: "world.json"},
	{Name: "USA", File: "usa.json"},
	{Name: "Technology", File: "tech.json"},
	{Name: "Science", File: "science.json"},
	{Name: "Business", File: "business.json"},
}

type ActiveCategory struct {
	File     string `json:"file"`
	Name     string `json:"name"`
	Position int    `json:"position"`
}

type CatalogItem struct {
	File     string `json:"file"`
	Name     string `json:"name"`
	Active   bool   `json:"active"`
	Position int    `json:"position"`
}

type SavedLink struct {
	ID         int64  `json:"id"`
	URL        string `json:"url"`
	Title      string `json:"title"`
	Domain     string `json:"domain"`
	StoryTitle string `json:"story_title"`
	SavedAt    int64  `json:"saved_at"`
}

type Settings struct {
	FontSize         string `json:"font_size"`
	ShowImages       bool   `json:"show_images"`
	HideRead         bool   `json:"hide_read"`
	LastCategoryFile string `json:"last_category_file"`
}

type Store struct {
	db *sql.DB
}

func DefaultDBPath() (string, error) {
	home, err := os.UserHomeDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(home, ".local", "share", "harbour-dailydeck", "dailydeck.db"), nil
}

func Open(dbPath string) (*Store, error) {
	if dbPath != ":memory:" {
		if err := os.MkdirAll(filepath.Dir(dbPath), 0o755); err != nil {
			return nil, fmt.Errorf("create db dir: %w", err)
		}
	}
	db, err := sql.Open("sqlite", dbPath)
	if err != nil {
		return nil, fmt.Errorf("open sqlite: %w", err)
	}
	db.SetMaxOpenConns(1)

	s := &Store{db: db}
	if err := s.migrate(); err != nil {
		_ = db.Close()
		return nil, err
	}
	if err := s.seedDefaults(); err != nil {
		_ = db.Close()
		return nil, err
	}
	_ = s.PruneOldReadStories(30 * 24 * time.Hour)
	return s, nil
}

func (s *Store) Close() error {
	return s.db.Close()
}

func (s *Store) migrate() error {
	stmts := []string{
		`PRAGMA busy_timeout=5000;`,
		`PRAGMA journal_mode=WAL;`,
		`CREATE TABLE IF NOT EXISTS catalog (
			file TEXT PRIMARY KEY,
			name TEXT NOT NULL,
			sort_index INTEGER NOT NULL
		);`,
		`CREATE TABLE IF NOT EXISTS active_categories (
			file TEXT PRIMARY KEY,
			name TEXT NOT NULL,
			position INTEGER NOT NULL
		);`,
		`CREATE TABLE IF NOT EXISTS editions (
			file TEXT PRIMARY KEY,
			edition_timestamp INTEGER NOT NULL,
			fetched_at INTEGER NOT NULL,
			normalized_json TEXT NOT NULL
		);`,
		`CREATE TABLE IF NOT EXISTS read_stories (
			story_key TEXT PRIMARY KEY,
			category_file TEXT NOT NULL,
			read_at INTEGER NOT NULL
		);`,
		`CREATE TABLE IF NOT EXISTS saved_links (
			id INTEGER PRIMARY KEY AUTOINCREMENT,
			url TEXT NOT NULL UNIQUE,
			title TEXT NOT NULL,
			domain TEXT NOT NULL,
			story_title TEXT NOT NULL,
			saved_at INTEGER NOT NULL
		);`,
		`CREATE TABLE IF NOT EXISTS settings (
			key TEXT PRIMARY KEY,
			value TEXT NOT NULL
		);`,
	}
	for _, q := range stmts {
		if _, err := s.db.Exec(q); err != nil {
			return fmt.Errorf("migrate: %w", err)
		}
	}
	return nil
}

func (s *Store) seedDefaults() error {
	var catCount int
	if err := s.db.QueryRow(`SELECT COUNT(*) FROM active_categories`).Scan(&catCount); err != nil {
		return err
	}
	if catCount == 0 {
		for i, c := range DefaultCategories {
			if _, err := s.db.Exec(
				`INSERT OR IGNORE INTO active_categories (file, name, position) VALUES (?, ?, ?)`,
				c.File, c.Name, i,
			); err != nil {
				return err
			}
		}
	}

	var catalogCount int
	if err := s.db.QueryRow(`SELECT COUNT(*) FROM catalog`).Scan(&catalogCount); err != nil {
		return err
	}
	if catalogCount == 0 {
		for i, c := range DefaultCategories {
			if _, err := s.db.Exec(
				`INSERT OR IGNORE INTO catalog (file, name, sort_index) VALUES (?, ?, ?)`,
				c.File, c.Name, i,
			); err != nil {
				return err
			}
		}
	}

	defaults := map[string]string{
		"font_size":          "medium",
		"show_images":        "false",
		"hide_read":          "false",
		"last_category_file": "world.json",
	}
	for k, v := range defaults {
		if _, err := s.db.Exec(`INSERT OR IGNORE INTO settings (key, value) VALUES (?, ?)`, k, v); err != nil {
			return err
		}
	}
	return nil
}

func (s *Store) PruneOldReadStories(maxAge time.Duration) error {
	cutoff := time.Now().Add(-maxAge).Unix()
	_, err := s.db.Exec(`DELETE FROM read_stories WHERE read_at < ?`, cutoff)
	return err
}

func (s *Store) ReplaceCatalog(entries []kagi.CatalogEntry) error {
	filtered := kagi.FilterCatalog(entries)
	if len(filtered) == 0 {
		return nil
	}
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	if _, err := tx.Exec(`DELETE FROM catalog`); err != nil {
		return err
	}
	for i, c := range filtered {
		if _, err := tx.Exec(`INSERT INTO catalog (file, name, sort_index) VALUES (?, ?, ?)`, c.File, c.Name, i); err != nil {
			return err
		}
	}
	return tx.Commit()
}

func (s *Store) GetCatalog() ([]CatalogItem, error) {
	rows, err := s.db.Query(`
		SELECT c.file, c.name, CASE WHEN a.file IS NOT NULL THEN 1 ELSE 0 END, COALESCE(a.position, -1)
		FROM catalog c
		LEFT JOIN active_categories a ON c.file = a.file
		ORDER BY c.sort_index ASC
	`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]CatalogItem, 0)
	for rows.Next() {
		var item CatalogItem
		var activeInt int
		if err := rows.Scan(&item.File, &item.Name, &activeInt, &item.Position); err != nil {
			return nil, err
		}
		item.Active = activeInt == 1
		out = append(out, item)
	}
	return out, rows.Err()
}

func (s *Store) GetActiveCategories() ([]ActiveCategory, error) {
	rows, err := s.db.Query(`SELECT file, name, position FROM active_categories ORDER BY position ASC`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]ActiveCategory, 0)
	for rows.Next() {
		var c ActiveCategory
		if err := rows.Scan(&c.File, &c.Name, &c.Position); err != nil {
			return nil, err
		}
		out = append(out, c)
	}
	return out, rows.Err()
}

func (s *Store) SetActiveCategories(cats []kagi.CatalogEntry) (string, error) {
	cleaned := kagi.FilterCatalog(cats)
	if len(cleaned) == 0 {
		return "", errors.New("at least one active category is required")
	}
	tx, err := s.db.Begin()
	if err != nil {
		return "", err
	}
	defer func() { _ = tx.Rollback() }()

	if _, err := tx.Exec(`DELETE FROM active_categories`); err != nil {
		return "", err
	}
	activeSet := make(map[string]bool, len(cleaned))
	for i, c := range cleaned {
		activeSet[c.File] = true
		if _, err := tx.Exec(`INSERT INTO active_categories (file, name, position) VALUES (?, ?, ?)`, c.File, c.Name, i); err != nil {
			return "", err
		}
	}

	var lastFile string
	_ = tx.QueryRow(`SELECT value FROM settings WHERE key = 'last_category_file'`).Scan(&lastFile)
	if !activeSet[lastFile] {
		lastFile = cleaned[0].File
		if _, err := tx.Exec(`INSERT OR REPLACE INTO settings (key, value) VALUES ('last_category_file', ?)`, lastFile); err != nil {
			return "", err
		}
	}
	if err := tx.Commit(); err != nil {
		return "", err
	}
	return lastFile, nil
}

func (s *Store) SaveEdition(ed *kagi.NormalizedEdition) error {
	b, err := json.Marshal(ed)
	if err != nil {
		return err
	}
	_, err = s.db.Exec(
		`INSERT OR REPLACE INTO editions (file, edition_timestamp, fetched_at, normalized_json) VALUES (?, ?, ?, ?)`,
		ed.File, ed.EditionTimestamp, ed.FetchedAt, string(b),
	)
	return err
}

func (s *Store) TouchEditionFetchedAt(file string, fetchedAt int64) error {
	_, err := s.db.Exec(`UPDATE editions SET fetched_at = ? WHERE file = ?`, fetchedAt, file)
	return err
}

func (s *Store) GetEdition(file string) (*kagi.NormalizedEdition, error) {
	var raw string
	var ts, fetchedAt int64
	err := s.db.QueryRow(
		`SELECT edition_timestamp, fetched_at, normalized_json FROM editions WHERE file = ?`,
		file,
	).Scan(&ts, &fetchedAt, &raw)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	var ed kagi.NormalizedEdition
	if err := json.Unmarshal([]byte(raw), &ed); err != nil {
		return nil, err
	}
	ed.EditionTimestamp = ts
	ed.FetchedAt = fetchedAt
	return &ed, nil
}

func (s *Store) ClearEditions() error {
	_, err := s.db.Exec(`DELETE FROM editions`)
	return err
}

func (s *Store) SetStoryRead(storyKey, categoryFile string, read bool) error {
	if read {
		_, err := s.db.Exec(
			`INSERT OR REPLACE INTO read_stories (story_key, category_file, read_at) VALUES (?, ?, ?)`,
			storyKey, categoryFile, time.Now().Unix(),
		)
		return err
	}
	_, err := s.db.Exec(`DELETE FROM read_stories WHERE story_key = ?`, storyKey)
	return err
}

func (s *Store) GetReadMap(categoryFile string) (map[string]bool, error) {
	rows, err := s.db.Query(`SELECT story_key FROM read_stories WHERE category_file = ?`, categoryFile)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	m := make(map[string]bool)
	for rows.Next() {
		var k string
		if err := rows.Scan(&k); err != nil {
			return nil, err
		}
		m[k] = true
	}
	return m, rows.Err()
}

func (s *Store) SaveLink(link SavedLink) error {
	if strings.TrimSpace(link.URL) == "" {
		return errors.New("url is required")
	}
	now := link.SavedAt
	if now == 0 {
		now = time.Now().Unix()
	}
	_, err := s.db.Exec(
		`INSERT OR IGNORE INTO saved_links (url, title, domain, story_title, saved_at) VALUES (?, ?, ?, ?, ?)`,
		strings.TrimSpace(link.URL),
		strings.TrimSpace(link.Title),
		strings.TrimSpace(link.Domain),
		strings.TrimSpace(link.StoryTitle),
		now,
	)
	return err
}

func (s *Store) DeleteSavedLink(urlStr string) error {
	_, err := s.db.Exec(`DELETE FROM saved_links WHERE url = ?`, strings.TrimSpace(urlStr))
	return err
}

func (s *Store) GetSavedLinks() ([]SavedLink, error) {
	rows, err := s.db.Query(`SELECT id, url, title, domain, story_title, saved_at FROM saved_links ORDER BY saved_at DESC, id DESC`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]SavedLink, 0)
	for rows.Next() {
		var l SavedLink
		if err := rows.Scan(&l.ID, &l.URL, &l.Title, &l.Domain, &l.StoryTitle, &l.SavedAt); err != nil {
			return nil, err
		}
		out = append(out, l)
	}
	return out, rows.Err()
}

func (s *Store) GetSavedURLSet() (map[string]bool, error) {
	rows, err := s.db.Query(`SELECT url FROM saved_links`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	m := make(map[string]bool)
	for rows.Next() {
		var u string
		if err := rows.Scan(&u); err != nil {
			return nil, err
		}
		m[u] = true
	}
	return m, rows.Err()
}

func (s *Store) GetSettings() (Settings, error) {
	rows, err := s.db.Query(`SELECT key, value FROM settings`)
	if err != nil {
		return Settings{}, err
	}
	defer rows.Close()

	cfg := Settings{
		FontSize:         "medium",
		ShowImages:       false,
		HideRead:         false,
		LastCategoryFile: "world.json",
	}
	for rows.Next() {
		var k, v string
		if err := rows.Scan(&k, &v); err != nil {
			return cfg, err
		}
		switch k {
		case "font_size":
			if v == "small" || v == "medium" || v == "large" {
				cfg.FontSize = v
			}
		case "show_images":
			cfg.ShowImages = v == "true"
		case "hide_read":
			cfg.HideRead = v == "true"
		case "last_category_file":
			if v != "" {
				cfg.LastCategoryFile = v
			}
		}
	}
	return cfg, rows.Err()
}

func (s *Store) UpdateSettings(patch map[string]string) (Settings, error) {
	for k, v := range patch {
		switch k {
		case "font_size":
			if v != "small" && v != "medium" && v != "large" {
				continue
			}
		case "show_images", "hide_read":
			if v != "true" && v != "false" {
				continue
			}
		case "last_category_file":
			if !kagi.IsSupportedCategoryFile(v) {
				continue
			}
		default:
			continue
		}
		if _, err := s.db.Exec(`INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)`, k, v); err != nil {
			return Settings{}, err
		}
	}
	return s.GetSettings()
}
