package updater

import (
	"crypto/sha256"
	"fmt"
	"os"
	"path/filepath"
	"testing"
)

func TestAlphaManifest(t *testing.T) {
	data := []byte("test archive")
	line := fmt.Sprintf("%x  core.zip\n", sha256.Sum256(data))
	text := "# alpha-9417623 102.2\n" + line
	manifest, err := parseAlphaManifest(text, "102.1")
	if err != nil || manifest.build != "102.2" || manifest.version != "alpha-9417623" {
		t.Fatalf("same-version rebuild: %v, %v", manifest, err)
	}
	path := filepath.Join(t.TempDir(), "core.zip")
	if err := os.WriteFile(path, data, 0600); err != nil {
		t.Fatal(err)
	}
	if err := manifest.verify(path); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte("different"), 0600); err != nil {
		t.Fatal(err)
	}
	if manifest.verify(path) == nil {
		t.Fatal("accepted mismatched package")
	}
	for _, invalid := range []string{line, text + line, "# alpha-9417623 101.8\n" + line, "# alpha-9417623 102.1\n" + line} {
		if _, err := parseAlphaManifest(invalid, "102.2"); err == nil {
			t.Fatalf("accepted stale or invalid manifest: %s", invalid)
		}
	}
}
