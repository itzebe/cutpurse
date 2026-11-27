// Package vaultbox is the shared /p/ type used by exhibit 3. Its field is
// unexported and its only write path is SetOwner, a method.
package vaultbox

// Box holds the vault's owner.
type Box struct {
	owner address
}

// SetOwner is the only way to write the box.
func (b *Box) SetOwner(addr address) {
	b.owner = addr
}

// Owner reads the box.
func (b *Box) Owner() address {
	return b.owner
}
