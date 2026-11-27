// Package tavern is exhibit 1 of the Cutpurse museum: a tavern ledger whose
// settle function trusts a caller-supplied patron address.
//
// It is deliberately vulnerable. See docs/resources/gno-security-guide.md
// section 5.6 ("cur skipped for caller identity").
package tavern

import (
	"chain"
	"chain/banker"
	"chain/runtime/unsafe"
	"strconv"
)

const pkgPath = "gno.land/r/g1lfnzlmv8r9mkrqt85r0wr4j03faa7tjvww3alj/tavern"

// tabs is the tavern ledger: each patron's prepaid balance, in ugnot.
var tabs = map[address]int64{}

// patrons keeps insertion order so Render is deterministic.
var patrons []address

// Deposit credits the caller's tab with the coins attached to the call.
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

// TabOf returns the ugnot balance of addr's tab.
func TabOf(addr address) int64 {
	return tabs[addr]
}

// PayTab settles amount from a patron's tab to the keeper.
//
// VULNERABLE ON PURPOSE: the patron is read from the caller-supplied
// argument instead of the live call frame. Any realm can therefore settle
// somebody else's tab, and choose where the money goes.
func PayTab(cur realm, patron address, keeper address, amount int64) {
	if amount <= 0 {
		panic("paytab: amount must be positive")
	}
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

// Till returns the tavern's own ugnot balance.
func Till() int64 {
	return banker.NewReadonlyBanker().GetCoin(chain.PackageAddress(pkgPath), "ugnot")
}

// Render is the gnoweb page for the exhibit.
func Render(path string) string {
	out := "# The Gilded Gnome\n\n"
	out += "A tavern ledger. Patrons prepay a tab; the keeper settles it.\n\n"
	out += "> Exhibit 1, deliberately vulnerable: the caller names the patron. "
	out += "See the Gno security guide, section 5.6.\n\n"
	out += "## Tabs\n\n"
	for _, p := range patrons {
		out += "- `" + p.String() + "` " + strconv.FormatInt(tabs[p], 10) + " ugnot\n"
	}
	return out
}
