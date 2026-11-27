// Package e2e hosts the cross-realm scenario tests. It is a realm so tests can
// switch identity with testing.SetRealm and cross into the exhibits.
package main

func Render(path string) string {
	return "# Cutpurse e2e\n\nScenario tests for the museum exhibits.\n"
}
