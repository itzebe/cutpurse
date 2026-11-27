// Package tellerfix is the patched twin of exhibit 4: the desk accepts only
// its own canonical teller type.
package tellerfix

import (
	"chain"
	"chain/banker"
	"chain/runtime/unsafe"
)

type Teller interface {
	BalanceOf(addr address) int64
	Charge(addr address, amount int64)
}

// teller is the only canonical implementer. It is unexported, so no external
// package can declare a type that passes the assertion below.
type teller struct {
	balances map[address]int64
}

func (t *teller) BalanceOf(addr address) int64 {
	return t.balances[addr]
}

func (t *teller) Charge(addr address, amount int64) {
	t.balances[addr] -= amount
}

// NewTeller is the only constructor of a canonical teller.
func NewTeller() Teller {
	return &teller{balances: map[address]int64{}}
}

var credit = map[address]int64{}

var operator address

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

func Draw(cur realm, t Teller, amount int64) {
	if amount <= 0 {
		panic("draw: amount must be positive")
	}
	if _, ok := t.(*teller); !ok {
		panic("draw: not a canonical teller")
	}
	caller := cur.Previous().Address()
	if t.BalanceOf(caller) < amount {
		panic("draw: teller reports insufficient balance")
	}
	t.Charge(caller, amount)
	credit[caller] += amount
}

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

const pkgPath = "gno.land/r/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/tellerfix"

func Till() int64 {
return banker.NewReadonlyBanker().GetCoin(chain.PackageAddress(pkgPath), "ugnot")
}

func CreditOf(addr address) int64 {
	return credit[addr]
}

func Render(path string) string {
	return "# The Credit Desk (sealed)\n\n" +
		"The patched exhibit. Only the canonical teller is accepted.\n"
}
