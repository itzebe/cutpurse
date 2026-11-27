// Command cutpurse-check finds, in any Gno realm tree, the four anti-patterns
// the museum demonstrates. It names the guide section and the exhibit that
// proves each one.
//
// It is a lead generator: it recognises the shapes it can see, not every way a
// realm can leak authority. A clean run is not a security review.
package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"sort"
	"strings"
)

func main() {
	asJSON := flag.Bool("json", false, "emit findings as JSON")
	flag.Usage = func() {
		fmt.Fprint(os.Stderr, "usage: cutpurse-check [-json] <dir>...\n")
	}
	flag.Parse()
	paths := flag.Args()
	if len(paths) == 0 {
		paths = []string{"."}
	}
	findings, files, err := check(paths)
	if err != nil {
		fmt.Fprintln(os.Stderr, "cutpurse-check:", err)
		os.Exit(2)
	}
	if *asJSON {
		enc := json.NewEncoder(os.Stdout)
		enc.SetIndent("", "  ")
		if err := enc.Encode(report{Files: files, Findings: findings}); err != nil {
			fmt.Fprintln(os.Stderr, "cutpurse-check:", err)
			os.Exit(2)
		}
	} else {
		printText(findings, files)
	}
	if len(findings) > 0 {
		os.Exit(1)
	}
}

type report struct {
	Files    int       `json:"files_scanned"`
	Findings []Finding `json:"findings"`
}

func printText(findings []Finding, files int) {
	for _, f := range findings {
		fmt.Printf("%s:%d  %s  %s\n", f.File, f.Line, f.Rule, f.Title)
		fmt.Printf("    %s\n", f.Func)
		fmt.Printf("    %s\n", f.Why)
		if f.Exhibit != "" {
			fmt.Printf("    demonstrated by: the %s exhibit (docs/EXHIBITS.md)\n", f.Exhibit)
		}
		fmt.Println()
	}
	realms := map[string]bool{}
	for _, f := range findings {
		realms[dirOf(f.File)] = true
	}
	switch n := len(findings); n {
	case 0:
		fmt.Printf("no finding in %d files\n", files)
	case 1:
		fmt.Printf("1 finding across %d realm(s), %d files scanned\n", len(realms), files)
	default:
		fmt.Printf("%d findings across %d realm(s), %d files scanned\n", n, len(realms), files)
	}
}

// dirOf returns the directory part of a reported path, so findings group by
// realm.
func dirOf(p string) string {
	if i := strings.LastIndex(p, "/"); i >= 0 {
		return p[:i]
	}
	return "."
}

func sortFindings(fs []Finding) {
	sort.SliceStable(fs, func(i, j int) bool {
		if fs[i].File != fs[j].File {
			return fs[i].File < fs[j].File
		}
		return fs[i].Line < fs[j].Line
	})
}
