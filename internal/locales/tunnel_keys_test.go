package locales

import (
	"encoding/json"
	"regexp"
	"strings"
	"testing"
)

var formatVerb = regexp.MustCompile(`%[sdv]`)

// Every language must carry the same tunnel status lines and ChatGPT
// instructions as English, with the same format verbs and the same number
// of instruction lines.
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
		if strings.HasPrefix(key, "tunnel.") {
			keys = append(keys, key)
		}
	}
	if len(keys) < 15 {
		t.Fatalf("English has only %d tunnel strings", len(keys))
	}
	for lang, table := range files {
		for key := range table {
			if strings.HasPrefix(key, "tunnel.") && english[key] == "" {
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
		if got, want := strings.Count(table["tunnel.steps"], "\n"), strings.Count(english["tunnel.steps"], "\n"); got != want {
			t.Errorf("%s: tunnel.steps has %d lines, want %d", lang, got+1, want+1)
		}
		if !strings.Contains(table["tunnel.steps"], "/mcp") {
			t.Errorf("%s: tunnel.steps does not mention /mcp", lang)
		}
	}
}
