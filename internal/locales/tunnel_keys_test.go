package locales

import (
	"encoding/json"
	"regexp"
	"strings"
	"testing"
)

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
		if strings.HasPrefix(key, "tunnel.") {
			keys = append(keys, key)
		}
	}
	for _, used := range []string{"tunnel.starting_cloudflared", "tunnel.starting_pinggy", "tunnel.active", "tunnel.paste_chatgpt", "tunnel.try_sse", "tunnel.cloudflared_timeout", "tunnel.exited", "tunnel.connected", "tunnel.waiting"} {
		if english[used] == "" {
			t.Fatalf("English lacks %s", used)
		}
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
	}
}
