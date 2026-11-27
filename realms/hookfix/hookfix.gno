// Package hookfix is the patched twin of exhibit 3: the hook is gone, so the
// vault never executes caller-supplied code while holding its own authority.
package hookfix

import (
	"chain"
	"chain/banker"
	"chain/runtime/unsafe"

	"gno.land/p/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/vaultbox"
)

var box = &vaultbox.Box{}
var hasOwner bool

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

// SetOwner still exists, and still refuses anything that is not a self-call.
// With no hook to launder authority, no external caller can satisfy it.
func SetOwner(cur realm, addr address) {
	if cur.Previous().Address() != cur.Address() {
		panic("setowner: realm-internal only")
	}
	box.SetOwner(addr)
	hasOwner = true
}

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
	out := "# The Sealed Vault (sealed)\n\n"
	out += "The patched exhibit. No caller-supplied code runs under the vault's authority.\n\n"
	if hasOwner {
		out += "Owner: `" + box.Owner().String() + "`\n"
	}
	return out
}
