// Package evil is the attacker's /p/ library for exhibit 3.
package evil

import "gno.land/p/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/vaultbox"

// Take is a TOP-LEVEL /p/ function, not a closure. When the vault invokes it
// under its own authority, no borrow rule fires, so this body runs with the
// vault's m.Realm and its write through the /p/-typed receiver commits.
func Take(state any, who address) {
	state.(*vaultbox.Box).SetOwner(who)
}
