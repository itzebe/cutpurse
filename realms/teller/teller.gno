// Package teller is exhibit 4: a credit desk that trusts any implementer of
// its Teller interface.
//
// Deliberately vulnerable. See docs/resources/gno-security-guide.md section 5.4
// ("Trusting an interface value without canonical-type check").
package teller

import (
	"chain"
	"chain/banker"
	"chain/runtime/unsafe"
)

// Teller is the external balance source the desk draws against.
type Teller interface {
	BalanceOf(addr address) int64
	Charge(addr address, amount int64)
}

var (
	credit   = map[address]int64{}
	operator address
)

// Fund tops up the desk's till; the first funder names the operator.
func Fund(cur realm) {
	if !cur.Previous().IsUserCall() {
		panic("fund: only a direct user call")
	}
	sent := unsafe.OriginSend()
	if len(sent) != 1 || sent[0].Denom != "ugnot" || sent[0].Amount <= 0 {
		panic("fund: send ugnot")
	}
	if operator == "" {
		operator = cur.Previous().Address()
	}
}

// Draw credits the caller up to what the teller says they hold.
//
// VULNERABLE ON PURPOSE: any type that implements Teller is accepted, so a
// caller can supply a teller that lies.
func Draw(cur realm, t Teller, amount int64) {
	if amount <= 0 {
		panic("draw: amount must be positive")
	}
	caller := cur.Previous().Address()
	if t.BalanceOf(caller) < amount {
		panic("draw: teller reports insufficient balance")
	}
	t.Charge(caller, amount)
	credit[caller] += amount
}

// CashOut pays the caller's credit from this realm's own coins.
func CashOut(cur realm) {
	caller := cur.Previous().Address()
	amt := credit[caller]
	if amt <= 0 {
		panic("cashout: nothing to pay")
	}
	credit[caller] = 0
	banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(
		cur.Address(),
		caller,
		chain.Coins{{Denom: "ugnot", Amount: amt}},
	)
}

const pkgPath = "gno.land/r/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/teller"

func Till() int64 {
return banker.NewReadonlyBanker().GetCoin(chain.PackageAddress(pkgPath), "ugnot")
}

func CreditOf(addr address) int64 {
	return credit[addr]
}

func Render(path string) string {
	return "# The Credit Desk\n\n" +
		"A desk that lends against an external teller's word.\n\n" +
		"> Exhibit 4, deliberately vulnerable: any Teller implementer is trusted. " +
		"See the Gno security guide, section 5.4.\n"
}
