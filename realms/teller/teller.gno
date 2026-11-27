// Package teller is exhibit 4: a credit desk that trusts any implementer of
// its Teller interface.
//
// Deliberately vulnerable. See docs/resources/gno-security-guide.md section 5.4
// ("Trusting an interface value without canonical-type check").
package teller

import (
	"chain"
	"chain/banker"
)

// Teller is the external balance source the desk draws against.
type Teller interface {
	BalanceOf(addr address) int64
	Charge(addr address, amount int64)
}

var credit = map[address]int64{}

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

func CreditOf(addr address) int64 {
	return credit[addr]
}

func Render(path string) string {
	return "# The Credit Desk\n\n" +
		"A desk that lends against an external teller's word.\n\n" +
		"> Exhibit 4, deliberately vulnerable: any Teller implementer is trusted. " +
		"See the Gno security guide, section 5.4.\n"
}
