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
	text := "# alpha-9417623\n" + line
	manifest, err := parseAlphaManifest(text)
	if err != nil || manifest.version != "alpha-9417623" {
		t.Fatalf("valid manifest: %v, %v", manifest, err)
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
	for _, invalid := range []string{
		line, text + line, "# alpha-9417623\n", "# alpha-9417623\ninvalid  core.zip",
		"# alpha-941762\n" + line, "# alpha-94176233\n" + line, "# alpha-9417623 extra\n" + line,
	} {
		if _, err := parseAlphaManifest(invalid); err == nil {
			t.Fatalf("accepted invalid manifest: %s", invalid)
		}
	}
}
