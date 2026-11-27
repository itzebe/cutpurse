// Package tavernfix is the patched twin of exhibit 1: the patron is derived
// from the live call frame, so nobody can settle somebody else's tab.
package tavernfix

import (
	"chain"
	"chain/banker"
	"chain/runtime/unsafe"
	"strconv"
)

const pkgPath = "gno.land/r/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/tavernfix"

var tabs = map[address]int64{}
var patrons []address

func Deposit(cur realm) {
	if !cur.Previous().IsUserCall() {
		panic("deposit: only a direct user call")
	}
	sent := unsafe.OriginSend()
	if len(sent) != 1 || sent[0].Denom != "ugnot" || sent[0].Amount <= 0 {
		panic("deposit: send ugnot")
	}
	caller := cur.Previous().Address()
	if _, seen := tabs[caller]; !seen {
		patrons = append(patrons, caller)
	}
	tabs[caller] += sent[0].Amount
}

func TabOf(addr address) int64 {
	return tabs[addr]
}

// PayTab settles the CALLER's own tab. There is no patron argument to forge.
func PayTab(cur realm, keeper address, amount int64) {
	if amount <= 0 {
		panic("paytab: amount must be positive")
	}
	patron := cur.Previous().Address()
	if tabs[patron] < amount {
		panic("paytab: tab too small")
	}
	tabs[patron] -= amount
	banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(
		cur.Address(),
		keeper,
		chain.Coins{{Denom: "ugnot", Amount: amount}},
	)
}

func Till() int64 {
	return banker.NewReadonlyBanker().GetCoin(chain.PackageAddress(pkgPath), "ugnot")
}

func Render(path string) string {
	out := "# The Gilded Gnome (sealed)\n\n"
	out += "The patched exhibit. The patron is derived from the live call frame.\n\n"
	out += "## Tabs\n\n"
	for _, p := range patrons {
		out += "- `" + p.String() + "` " + strconv.FormatInt(tabs[p], 10) + " ugnot\n"
	}
	return out
}
