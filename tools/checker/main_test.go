package main

import (
	"os"
	"strings"
	"testing"
)

// The museum is the checker's falsification set: each exhibit must fire the rule
// it demonstrates, and its patched twin must stay silent. If a rule starts
// firing on a twin, or stops firing on its exhibit, this test fails.
func TestMuseumPairs(t *testing.T) {
	want := map[string]string{
		"../../realms/tavern":    "§5.6",
		"../../realms/ledger":    "§5.1",
		"../../realms/hook":      "§5.3",
		"../../realms/teller":    "§5.4",
		"../../realms/tavernfix": "",
		"../../realms/ledgerfix": "",
		"../../realms/hookfix":   "",
		"../../realms/tellerfix": "",
	}
	for dir, rule := range want {
		findings, _, err := check([]string{dir})
		if err != nil {
			t.Fatalf("%s: %v", dir, err)
		}
		switch {
		case rule == "" && len(findings) != 0:
			t.Errorf("%s: patched twin must be clean, got %+v", dir, findings)
		case rule != "" && !hasRule(findings, rule):
			t.Errorf("%s: expected a %s finding, got %+v", dir, rule, findings)
		}
	}
}

// The whole tree must yield exactly the four exhibits, so a false positive
// anywhere in the repository is a test failure, not a surprise in CI.
func TestWholeTree(t *testing.T) {
	findings, files, err := check([]string{"../../realms"})
	if err != nil {
		t.Fatal(err)
	}
	if files < 10 {
		t.Fatalf("only %d files scanned; the walk is broken", files)
	}
	if len(findings) != 4 {
		t.Fatalf("expected exactly 4 findings, got %d: %+v", len(findings), findings)
	}
	for _, f := range findings {
		if f.Why == "" || f.Exhibit == "" || f.Rule == "" {
			t.Errorf("incomplete finding: %+v", f)
		}
		if _, err := os.Stat(f.File); err != nil {
			t.Errorf("%s: finding points at a file that does not exist", f.File)
		}
		if !strings.Contains(f.Func, "(") {
			t.Errorf("%s: finding has no function signature: %q", f.File, f.Func)
		}
	}
}

func hasRule(fs []Finding, rule string) bool {
	for _, f := range fs {
		if f.Rule == rule {
			return true
		}
	}
	return false
}
