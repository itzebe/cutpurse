// Package hook is exhibit 3: a vault that invokes a caller-supplied /p/
// function while holding its own realm authority.
//
// Deliberately vulnerable. See docs/resources/gno-security-guide.md section 5.3
// ("Accepting an attacker callback under your own authority").
package hook

import (
	"chain"
	"chain/banker"
	"chain/runtime/unsafe"

	"gno.land/p/g1lfnzlmv8r9mkrqt85r0wr4j03faa7tjvww3alj/vaultbox"
)

var box = &vaultbox.Box{}
var hasOwner bool

// Deposit funds the vault; the first deposit names the owner.
func Deposit(cur realm) {
	if !cur.Previous().IsUserCall() {
		panic("deposit: only a direct user call")
	}
	sent := unsafe.OriginSend()
	if len(sent) != 1 || sent[0].Denom != "ugnot" || sent[0].Amount <= 0 {
		panic("deposit: send ugnot")
	}
	if !hasOwner {
		box.SetOwner(cur.Previous().Address())
		hasOwner = true
	}
}

// ApplyHook runs a caller-supplied hook with this realm's box and the
// caller's address.
//
// VULNERABLE ON PURPOSE: fn runs while m.Realm is this realm. A top-level
// /p/ function triggers no borrow, so it executes with this realm's authority
// and its write to the box commits.
func ApplyHook(cur realm, fn func(any, address)) {
	fn(box, cur.Previous().Address())
}

// Withdraw sends the whole vault to `to`, but only for the owner.
func Withdraw(cur realm, to address) {
	if !hasOwner || cur.Previous().Address() != box.Owner() {
		panic("withdraw: caller is not the owner")
	}
	amt := banker.NewReadonlyBanker().GetCoin(cur.Address(), "ugnot")
	if amt <= 0 {
		panic("withdraw: vault is empty")
	}
	banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(
		cur.Address(),
		to,
		chain.Coins{{Denom: "ugnot", Amount: amt}},
	)
}

func Owner() address {
	return box.Owner()
}

func Render(path string) string {
	out := "# The Sealed Vault\n\n"
	out += "A vault with one owner, one box, and one hook.\n\n"
	out += "> Exhibit 3, deliberately vulnerable: the vault runs caller-supplied "
	out += "code under its own authority. See the Gno security guide, section 5.3.\n\n"
	if hasOwner {
		out += "Owner: `" + box.Owner().String() + "`\n"
	}
	return out
}
