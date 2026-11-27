package main

import (
	"fmt"
	"go/ast"
	"go/parser"
	"go/token"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
)

// Finding is one anti-pattern occurrence, with the guide section that names it
// and the exhibit that demonstrates it.
type Finding struct {
	File    string `json:"file"`
	Line    int    `json:"line"`
	Rule    string `json:"rule"`
	Title   string `json:"title"`
	Func    string `json:"func"`
	Why     string `json:"why"`
	Exhibit string `json:"exhibit,omitempty"`
}

type fileEntry struct {
	path string
	file *ast.File
}

type packageInfo struct {
	fset    *token.FileSet
	files   []*fileEntry
	vars    map[string]bool
	ifaces  map[string]bool
	structs map[string]bool
	methods map[string][]*ast.FuncDecl
}

func check(paths []string) ([]Finding, int, error) {
	p := &packageInfo{
		fset:    token.NewFileSet(),
		vars:    map[string]bool{},
		ifaces:  map[string]bool{},
		structs: map[string]bool{},
		methods: map[string][]*ast.FuncDecl{},
	}
	for _, root := range paths {
		err := filepath.WalkDir(root, func(path string, d fs.DirEntry, err error) error {
			if err != nil {
				return err
			}
			if d.IsDir() || !strings.HasSuffix(path, ".gno") {
				return nil
			}
			src, err := os.ReadFile(path)
			if err != nil {
				return err
			}
			f, err := parser.ParseFile(p.fset, path, src, 0)
			if err != nil {
				return fmt.Errorf("%s: %w", path, err)
			}
			p.files = append(p.files, &fileEntry{path: path, file: f})
			return nil
		})
		if err != nil {
			return nil, 0, err
		}
	}
	p.collect()

	findings := append(p.ruleIdentityFromArgument(), p.rulePointerLeak()...)
	findings = append(findings, p.ruleCallback()...)
	findings = append(findings, p.ruleInterfaceNoCheck()...)
	sortFindings(findings)
	return findings, len(p.files), nil
}

// collect records the package-level facts the rules need to tell a realm's own
// state from a local variable.
func (p *packageInfo) collect() {
	for _, fe := range p.files {
		for _, decl := range fe.file.Decls {
			switch d := decl.(type) {
			case *ast.GenDecl:
				for _, spec := range d.Specs {
					switch s := spec.(type) {
					case *ast.ValueSpec:
						if d.Tok == token.VAR {
							for _, n := range s.Names {
								p.vars[n.Name] = true
							}
						}
					case *ast.TypeSpec:
						switch s.Type.(type) {
						case *ast.InterfaceType:
							p.ifaces[s.Name.Name] = true
						case *ast.StructType:
							p.structs[s.Name.Name] = true
						}
					}
				}
			case *ast.FuncDecl:
				if recv := receiverType(d); recv != "" {
					p.methods[recv] = append(p.methods[recv], d)
				}
			}
		}
	}
}

// ruleIdentityFromArgument: §5.6. Realm state keyed by an address argument is
// debited, and the caller is never read from the call frame.
func (p *packageInfo) ruleIdentityFromArgument() []Finding {
	var out []Finding
	for _, fe := range p.files {
		for _, decl := range fe.file.Decls {
			fd, ok := decl.(*ast.FuncDecl)
			if !ok || fd.Body == nil || !fd.Name.IsExported() || !p.realmFirst(fd) {
				continue
			}
			addr := map[string]bool{}
			for name, typ := range p.params(fd) {
				if id, ok := typ.(*ast.Ident); ok && id.Name == "address" {
					addr[name] = true
				}
			}
			if len(addr) == 0 || p.callsMethod(fd, "Previous") {
				continue
			}
			if key, ok := p.debitsMapByParam(fd, addr); ok {
				out = append(out, Finding{
					File: fe.path, Line: p.line(fd),
					Rule: "§5.6", Title: "caller identity taken from an argument",
					Func:    p.signature(fd),
					Why:     key + " is debited from an address argument, and cur.Previous() never appears in the body",
					Exhibit: "tavern",
				})
			}
		}
	}
	return out
}

// rulePointerLeak: §5.1. An exported function hands out a pointer to live
// realm state, and the pointed-to type has an exported method that can write
// through it.
func (p *packageInfo) rulePointerLeak() []Finding {
	var out []Finding
	for _, fe := range p.files {
		for _, decl := range fe.file.Decls {
			fd, ok := decl.(*ast.FuncDecl)
			if !ok || fd.Body == nil || !fd.Name.IsExported() || p.realmFirst(fd) {
				continue
			}
			if fd.Recv != nil || fd.Type.Results == nil || len(fd.Type.Results.List) != 1 {
				continue
			}
			star, ok := fd.Type.Results.List[0].Type.(*ast.StarExpr)
			if !ok {
				continue
			}
			named, ok := star.X.(*ast.Ident)
			if !ok || !p.structs[named.Name] || !p.mutableThrough(named.Name) {
				continue
			}
			if src, ok := p.returnsLiveState(fd); ok {
				out = append(out, Finding{
					File: fe.path, Line: p.line(fd),
					Rule: "§5.1", Title: "pointer into mutable state",
					Func:    p.signature(fd),
					Why:     "returns " + src + ", live realm state, and *" + named.Name + " has an exported method that writes through it",
					Exhibit: "ledger",
				})
			}
		}
	}
	return out
}

// ruleCallback: §5.3. The realm invokes a function value the caller supplied.
func (p *packageInfo) ruleCallback() []Finding {
	var out []Finding
	for _, fe := range p.files {
		for _, decl := range fe.file.Decls {
			fd, ok := decl.(*ast.FuncDecl)
			if !ok || fd.Body == nil || !fd.Name.IsExported() || !p.realmFirst(fd) {
				continue
			}
			for name, typ := range p.params(fd) {
				if _, ok := typ.(*ast.FuncType); !ok || name == "" {
					continue
				}
				if p.callsIdent(fd, name) {
					out = append(out, Finding{
						File: fe.path, Line: p.line(fd),
						Rule: "§5.3", Title: "attacker callback run under the realm's authority",
						Func:    p.signature(fd),
						Why:     "calls " + name + "(), a function value the caller supplied, inside the realm's own frame",
						Exhibit: "hook",
					})
				}
			}
		}
	}
	return out
}

// ruleInterfaceNoCheck: §5.4. An interface argument is trusted without a
// canonical-type check.
func (p *packageInfo) ruleInterfaceNoCheck() []Finding {
	var out []Finding
	for _, fe := range p.files {
		for _, decl := range fe.file.Decls {
			fd, ok := decl.(*ast.FuncDecl)
			if !ok || fd.Body == nil || !fd.Name.IsExported() || !p.realmFirst(fd) {
				continue
			}
			for name, typ := range p.params(fd) {
				id, ok := typ.(*ast.Ident)
				if !ok || name == "" || !p.ifaces[id.Name] {
					continue
				}
				if !p.callsOn(fd, name) || p.assertsOn(fd, name) {
					continue
				}
				out = append(out, Finding{
					File: fe.path, Line: p.line(fd),
					Rule: "§5.4", Title: "interface value trusted without a canonical-type check",
					Func:    p.signature(fd),
					Why:     "calls methods on " + name + " (" + id.Name + ") with no " + name + ".(*T) assertion in the body",
					Exhibit: "teller",
				})
			}
		}
	}
	return out
}

// --- helpers ---------------------------------------------------------------

func receiverType(fd *ast.FuncDecl) string {
	if fd.Recv == nil || len(fd.Recv.List) == 0 {
		return ""
	}
	t := fd.Recv.List[0].Type
	if star, ok := t.(*ast.StarExpr); ok {
		t = star.X
	}
	if id, ok := t.(*ast.Ident); ok {
		return id.Name
	}
	return ""
}

// realmFirst reports whether the function's first parameter is `cur realm`.
func (p *packageInfo) realmFirst(fd *ast.FuncDecl) bool {
	if fd.Type.Params == nil || len(fd.Type.Params.List) == 0 {
		return false
	}
	id, ok := fd.Type.Params.List[0].Type.(*ast.Ident)
	return ok && id.Name == "realm"
}

func (p *packageInfo) params(fd *ast.FuncDecl) map[string]ast.Expr {
	out := map[string]ast.Expr{}
	if fd.Type.Params == nil {
		return out
	}
	for _, field := range fd.Type.Params.List {
		for _, n := range field.Names {
			out[n.Name] = field.Type
		}
	}
	return out
}

func (p *packageInfo) callsMethod(fd *ast.FuncDecl, sel string) bool {
	found := false
	ast.Inspect(fd.Body, func(n ast.Node) bool {
		if call, ok := n.(*ast.CallExpr); ok {
			if s, ok := call.Fun.(*ast.SelectorExpr); ok && s.Sel.Name == sel {
				found = true
			}
		}
		return !found
	})
	return found
}

func (p *packageInfo) callsIdent(fd *ast.FuncDecl, name string) bool {
	found := false
	ast.Inspect(fd.Body, func(n ast.Node) bool {
		call, ok := n.(*ast.CallExpr)
		if !ok {
			return !found
		}
		switch f := call.Fun.(type) {
		case *ast.Ident:
			found = f.Name == name
		case *ast.SelectorExpr:
			if x, ok := f.X.(*ast.Ident); ok {
				found = x.Name == name
			}
		}
		return !found
	})
	return found
}

func (p *packageInfo) callsOn(fd *ast.FuncDecl, name string) bool {
	found := false
	ast.Inspect(fd.Body, func(n ast.Node) bool {
		if call, ok := n.(*ast.CallExpr); ok {
			if s, ok := call.Fun.(*ast.SelectorExpr); ok {
				if x, ok := s.X.(*ast.Ident); ok && x.Name == name {
					found = true
				}
			}
		}
		return !found
	})
	return found
}

func (p *packageInfo) assertsOn(fd *ast.FuncDecl, name string) bool {
	found := false
	ast.Inspect(fd.Body, func(n ast.Node) bool {
		if ta, ok := n.(*ast.TypeAssertExpr); ok {
			if x, ok := ta.X.(*ast.Ident); ok && x.Name == name {
				found = true
			}
		}
		return !found
	})
	return found
}

// debitsMapByParam finds a package-level map indexed by an address parameter
// and reduced: m[p] -= x, m[p] = 0, delete(m, p), m[p]--.
// debitsMapByParam finds a package-level map indexed by an address parameter
// and reduced: m[p] -= x, m[p] = 0, delete(m, p), m[p]--.
func (p *packageInfo) debitsMapByParam(fd *ast.FuncDecl, addr map[string]bool) (string, bool) {
	key := ""
	ast.Inspect(fd.Body, func(n ast.Node) bool {
		switch s := n.(type) {
		case *ast.AssignStmt:
			for _, lhs := range s.Lhs {
				if k, ok := p.mapIndexByParam(lhs, addr); ok && debits(s.Tok) {
					key = k
				}
			}
		case *ast.IncDecStmt:
			if k, ok := p.mapIndexByParam(s.X, addr); ok {
				key = k
			}
		case *ast.CallExpr:
			if id, ok := s.Fun.(*ast.Ident); ok && id.Name == "delete" && len(s.Args) == 2 {
				idx := &ast.IndexExpr{X: s.Args[0], Index: s.Args[1]}
				if k, ok := p.mapIndexByParam(idx, addr); ok {
					key = k
				}
			}
		}
		return key == ""
	})
	return key, key != ""
}

func debits(tok token.Token) bool {
	switch tok {
	case token.SUB_ASSIGN, token.ASSIGN, token.REM_ASSIGN, token.QUO_ASSIGN:
		return true
	}
	return false
}

func (p *packageInfo) mapIndexByParam(e ast.Expr, addr map[string]bool) (string, bool) {
	idx, ok := e.(*ast.IndexExpr)
	if !ok {
		return "", false
	}
	x, ok := idx.X.(*ast.Ident)
	if !ok || !p.vars[x.Name] {
		return "", false
	}
	k, ok := idx.Index.(*ast.Ident)
	if !ok || !addr[k.Name] {
		return "", false
	}
	return x.Name + "[" + k.Name + "]", true
}

// mutableThrough reports whether the named struct has an exported method that
// takes `cur realm`, i.e. something a caller could drive through the pointer.
func (p *packageInfo) mutableThrough(name string) bool {
	for _, m := range p.methods[name] {
		if m.Name.IsExported() && p.realmFirst(m) {
			return true
		}
	}
	return false
}

// returnsLiveState reports whether the body returns a reference to package
// state, and names it for the finding.
func (p *packageInfo) returnsLiveState(fd *ast.FuncDecl) (string, bool) {
	found := ""
	ast.Inspect(fd.Body, func(n ast.Node) bool {
		ret, ok := n.(*ast.ReturnStmt)
		if !ok || len(ret.Results) != 1 {
			return true
		}
		switch e := ret.Results[0].(type) {
		case *ast.IndexExpr:
			if x, ok := e.X.(*ast.Ident); ok && p.vars[x.Name] {
				found = x.Name + "[…]"
			}
		case *ast.UnaryExpr:
			if x, ok := e.X.(*ast.Ident); ok && p.vars[x.Name] {
				found = "&" + x.Name
			}
		}
		return found == ""
	})
	return found, found != ""
}

func (p *packageInfo) line(fd *ast.FuncDecl) int {
	return p.fset.Position(fd.Pos()).Line
}

func (p *packageInfo) signature(fd *ast.FuncDecl) string {
	var b strings.Builder
	if recv := receiverType(fd); recv != "" {
		b.WriteString("(" + recv + ") ")
	}
	b.WriteString(fd.Name.Name + "(")
	if fd.Type.Params != nil {
		first := true
		for _, field := range fd.Type.Params.List {
			for _, n := range field.Names {
				if !first {
					b.WriteString(", ")
				}
				first = false
				b.WriteString(n.Name + " " + typeName(field.Type))
			}
		}
	}
	b.WriteString(")")
	return b.String()
}

func typeName(e ast.Expr) string {
	switch t := e.(type) {
	case *ast.Ident:
		return t.Name
	case *ast.StarExpr:
		return "*" + typeName(t.X)
	case *ast.SelectorExpr:
		return typeName(t.X) + "." + t.Sel.Name
	case *ast.FuncType:
		return "func(…)"
	case *ast.ArrayType:
		return "[]" + typeName(t.Elt)
	}
	return "…"
}
