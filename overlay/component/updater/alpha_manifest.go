package updater

import (
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"strings"

	C "github.com/metacubex/mihomo/constant"
)

type alphaManifest struct {
	version string
	build   string
	hashes  map[string]string
}

func (u *CoreUpdater) alphaManifest() (*alphaManifest, error) {
	text, err := u.getLatestVersion(baseAlphaURL + "SHA256SUMS?from=" + C.BuildID)
	if err != nil {
		return nil, err
	}
	return parseAlphaManifest(text, C.BuildID)
}

// Read version, build and checksums from one snapshot of the rolling release.
func parseAlphaManifest(text, installed string) (*alphaManifest, error) {
	header, sums, ok := strings.Cut(text, "\n")
	match := regexp.MustCompile(`^# (alpha-[a-f0-9]{7,40}) ([0-9]+\.[0-9]+)$`).FindStringSubmatch(header)
	if !ok || match == nil {
		return nil, fmt.Errorf("invalid Alpha manifest header")
	}
	var run, attempt, localRun, localAttempt uint64
	if _, err := fmt.Sscanf(match[2], "%d.%d", &run, &attempt); err != nil {
		return nil, err
	}
	if _, err := fmt.Sscanf(installed, "%d.%d", &localRun, &localAttempt); err != nil {
		return nil, err
	}
	if run < localRun || (run == localRun && attempt < localAttempt) {
		return nil, fmt.Errorf("stale Alpha manifest: %s precedes %s", match[2], installed)
	}
	m := &alphaManifest{version: match[1], build: match[2], hashes: make(map[string]string)}
	for _, line := range strings.Split(strings.TrimSpace(sums), "\n") {
		digest, name, found := strings.Cut(line, "  ")
		data, err := hex.DecodeString(digest)
		if !found || err != nil || len(data) != sha256.Size || name == "" || m.hashes[name] != "" {
			return nil, fmt.Errorf("invalid or duplicate Alpha checksum")
		}
		m.hashes[name] = digest
	}
	return m, nil
}

func (m *alphaManifest) verify(path string) error {
	file, err := os.Open(path)
	if err != nil {
		return err
	}
	defer file.Close()
	hash := sha256.New()
	if _, err := io.Copy(hash, file); err != nil {
		return err
	}
	name := filepath.Base(path)
	if hex.EncodeToString(hash.Sum(nil)) != m.hashes[name] {
		return fmt.Errorf("SHA256 mismatch for %s (build %s)", name, m.build)
	}
	return nil
}
