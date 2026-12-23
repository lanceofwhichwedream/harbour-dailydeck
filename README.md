# Kagi News Reader (`harbour-kaginews`)

A keypad-first **Kagi News** reader for the **Commodore Callback 8020** running **Sailfish OS 5.3** (`aarch64`).

## Features

- **Keypad-first navigation:** Physical D-pad + numeric shortcuts across Feeds, Categories, Stories, Saved Links, and Settings.
- **Socket-activated Go backend:** Fetches and normalizes Kagi News feeds with local caching and saved-links persistence.
- **Native Sailfish Silica UI:** Built for the 480×640 portrait screen with Sailfish Cover support.

## Build

```bash
# Run Go tests
go test -v ./...

# Cross-compile helper binary for aarch64
CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -ldflags="-s -w" -o build/kaginews .

# Build aarch64 RPM
rpmbuild -bb --target aarch64-linux \
  --define "_topdir $(pwd)/rpmbuild" \
  --define "_sourcedir $(pwd)" \
  --define "_binaries_in_noarch_packages_terminate_build 0" \
  --define "__os_install_post %{nil}" \
  rpm/harbour-kaginews.spec
```

## License

MIT — see [LICENSE](LICENSE).
