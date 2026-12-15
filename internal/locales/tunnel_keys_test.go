package locales

import (
	"encoding/json"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"testing"
)

func translatedTunnelKey(key string) bool {
	return strings.HasPrefix(key, "tunnel.") || strings.HasPrefix(key, "gui.named_")
}

var usedKeyPattern = regexp.MustCompile(`"((?:tunnel\.|gui\.named_)[a-z_.]*[a-z_])"`)

// usedTunnelKeys lists the keys the server and GUI sources pass to T.
func usedTunnelKeys(t *testing.T) []string {
	t.Helper()
	seen := map[string]bool{}
	for _, dir := range []string{"../server", "../../cmd/devspace-gui"} {
		files, err := filepath.Glob(filepath.Join(dir, "*.go"))
		if err != nil || len(files) == 0 {
			t.Fatalf("no sources in %s: %v", dir, err)
		}
		for _, file := range files {
			if strings.HasSuffix(file, "_test.go") {
				continue
			}
			data, err := os.ReadFile(file)
			if err != nil {
				t.Fatal(err)
			}
			for _, match := range usedKeyPattern.FindAllStringSubmatch(string(data), -1) {
				seen[match[1]] = true
			}
		}
	}
	var keys []string
	for key := range seen {
		keys = append(keys, key)
	}
	sort.Strings(keys)
	if len(keys) < 20 {
		t.Fatalf("found only %v", keys)
	}
	return keys
}

var formatVerb = regexp.MustCompile(`%[sdv]`)

// Every language must carry the tunnel texts the console prints, with the
// same format verbs as English.
func TestTunnelStringsCompleteInEveryLanguage(t *testing.T) {
	files := map[string]map[string]string{}
	entries, err := localeFS.ReadDir(".")
	if err != nil {
		t.Fatal(err)
	}
	for _, entry := range entries {
		data, err := localeFS.ReadFile(entry.Name())
		if err != nil {
			t.Fatal(err)
		}
		var lf localeFile
		if err := json.Unmarshal(stripBOM(data), &lf); err != nil {
			t.Fatalf("%s: %v", entry.Name(), err)
		}
		files[lf.Lang] = lf.Strings
	}
	english := files["en"]
	var keys []string
	for key := range english {
		if translatedTunnelKey(key) {
			keys = append(keys, key)
		}
	}
	// Every tunnel and permanent-address text the code uses exists.
	for _, used := range usedTunnelKeys(t) {
		if english[used] == "" {
			t.Errorf("English lacks %s", used)
		}
	}
	for lang, table := range files {
		for key := range table {
			if translatedTunnelKey(key) && english[key] == "" {
				t.Errorf("%s: obsolete key %s", lang, key)
			}
		}
		for _, key := range keys {
			value := table[key]
			if strings.TrimSpace(value) == "" {
				t.Errorf("%s: missing %s", lang, key)
				continue
			}
			if got, want := strings.Join(formatVerb.FindAllString(value, -1), ""), strings.Join(formatVerb.FindAllString(english[key], -1), ""); got != want {
				t.Errorf("%s: %s has verbs %q, want %q", lang, key, got, want)
			}
		}
	}
}
