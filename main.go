package main

import (
	"context"
	"fmt"
	"net"
	"net/http"
	"os"
	"os/signal"
	"strconv"
	"strings"
	"syscall"
	"time"

	"callback-kagi-news/internal/kagi"
	"callback-kagi-news/internal/server"
	"callback-kagi-news/internal/store"
)

const (
	defaultListenAddr = "127.0.0.1:18021"
	idleTimeout       = 90 * time.Second
)

func main() {
	if len(os.Args) < 2 {
		usage()
		os.Exit(1)
	}

	dbPath, err := store.DefaultDBPath()
	if err != nil {
		fmt.Fprintf(os.Stderr, "error: %v\n", err)
		os.Exit(1)
	}
	if envDB := os.Getenv("KAGINEWS_DB"); envDB != "" {
		dbPath = envDB
	}

	st, err := store.Open(dbPath)
	if err != nil {
		fmt.Fprintf(os.Stderr, "error opening db: %v\n", err)
		os.Exit(1)
	}
	defer st.Close()

	srv := server.New(st, os.Getenv("KAGINEWS_BASE_URL"))

	switch os.Args[1] {
	case "daemon":
		if err := runDaemon(srv); err != nil {
			fmt.Fprintf(os.Stderr, "daemon error: %v\n", err)
			os.Exit(1)
		}
	case "feed":
		file := "world.json"
		if len(os.Args) >= 3 {
			arg := strings.TrimSpace(os.Args[2])
			if !strings.HasSuffix(arg, ".json") {
				arg += ".json"
			}
			file = arg
		}
		ed, err := srv.FetchFeed(context.Background(), file, false)
		if err != nil {
			fmt.Fprintf(os.Stderr, "error: %v\n", err)
			os.Exit(1)
		}
		fmt.Printf("=== %s (%d stories) ===\n", ed.Category, len(ed.Stories))
		for _, story := range ed.Stories {
			mark := " "
			if story.Read {
				mark = "✓"
			}
			fmt.Printf("[%s] %2d. [%s] %s (%d sources)\n", mark, story.Index, story.Tag, story.Title, story.SourceCount)
		}
	case "categories":
		items, _, err := srv.SyncCatalog(context.Background(), false)
		if err != nil {
			fmt.Fprintf(os.Stderr, "error: %v\n", err)
			os.Exit(1)
		}
		for _, c := range items {
			mark := " "
			if c.Active {
				mark = "*"
			}
			fmt.Printf("[%s] %-28s %s\n", mark, c.Name, c.File)
		}
	case "saved":
		links, err := st.GetSavedLinks()
		if err != nil {
			fmt.Fprintf(os.Stderr, "error: %v\n", err)
			os.Exit(1)
		}
		if len(links) == 0 {
			fmt.Println("No saved links.")
			return
		}
		for _, l := range links {
			fmt.Printf("- [%s] %s\n  %s\n", l.Domain, l.Title, l.URL)
		}
	default:
		usage()
		os.Exit(1)
	}
}

func usage() {
	fmt.Println("Usage: kaginews <daemon|feed [category]|categories|saved>")
}

func systemdListener() (net.Listener, bool, error) {
	fds, err := strconv.Atoi(os.Getenv("LISTEN_FDS"))
	if err != nil || fds < 1 {
		return nil, false, nil
	}
	f := os.NewFile(uintptr(3), "systemd-socket")
	if f == nil {
		return nil, false, fmt.Errorf("invalid systemd socket fd")
	}
	ln, err := net.FileListener(f)
	_ = f.Close()
	if err != nil {
		return nil, false, err
	}
	return ln, true, nil
}

func runDaemon(srv *server.Server) error {
	ln, socketActivated, err := systemdListener()
	if err != nil {
		return err
	}
	if !socketActivated {
		addr := os.Getenv("KAGINEWS_LISTEN")
		if addr == "" {
			addr = defaultListenAddr
		}
		ln, err = net.Listen("tcp", addr)
		if err != nil {
			return err
		}
	}

	httpSrv := &http.Server{
		Handler:           srv.Handler(),
		ReadHeaderTimeout: 10 * time.Second,
	}

	sigCh := make(chan os.Signal, 1)
	signal.Notify(sigCh, syscall.SIGINT, syscall.SIGTERM)

	errCh := make(chan error, 1)
	go func() {
		if err := httpSrv.Serve(ln); err != nil && err != http.ErrServerClosed {
			errCh <- err
		}
		close(errCh)
	}()

	idle := time.NewTimer(idleTimeout)
	defer idle.Stop()

	for {
		select {
		case <-srv.ActivityChan():
			if !idle.Stop() {
				select {
				case <-idle.C:
				default:
				}
			}
			idle.Reset(idleTimeout)
		case <-idle.C:
			if socketActivated {
				ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
				defer cancel()
				return httpSrv.Shutdown(ctx)
			}
			idle.Reset(idleTimeout)
		case <-sigCh:
			ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
			defer cancel()
			return httpSrv.Shutdown(ctx)
		case err := <-errCh:
			return err
		}
	}
}

var _ = kagi.BaseURL
