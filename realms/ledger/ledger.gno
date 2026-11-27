// Package ledger is exhibit 2: a deposit ledger whose getter returns a pointer
// into live state, and whose Account type has an exported mutator.
//
// Deliberately vulnerable. See docs/resources/gno-security-guide.md section 5.1
// ("Exposing a pointer to mutable state").
package ledger

import (
	"chain"
	"chain/banker"
	"chain/runtime/unsafe"
	"strconv"
)

const pkgPath = "gno.land/r/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/ledger"

// Account is a patron's running balance.
type Account struct {
	Owner   address
	Balance int64
}

var accounts = map[address]*Account{}
var owners []address

func Deposit(cur realm) {
	if !cur.Previous().IsUserCall() {
		panic("deposit: only a direct user call")
	}
	sent := unsafe.OriginSend()
	if len(sent) != 1 || sent[0].Denom != "ugnot" || sent[0].Amount <= 0 {
		panic("deposit: send ugnot")
	}
	caller := cur.Previous().Address()
	acct := accounts[caller]
	if acct == nil {
		acct = &Account{Owner: caller}
		accounts[caller] = acct
		owners = append(owners, caller)
	}
	acct.Balance += sent[0].Amount
}

// AccountOf returns the account of addr.
//
// VULNERABLE ON PURPOSE: it returns a pointer into live state, so any caller
// can invoke Account methods on it. Those writes are borrowed back to this
// realm and commit.
func AccountOf(addr address) *Account {
	return accounts[addr]
}

// Transfer debits this account and sends the coins to `to`.
//
// VULNERABLE ON PURPOSE: an exported mutator on a type that AccountOf leaks.
// The realm entry point Send is supposed to be the only way in.
func (a *Account) Transfer(cur realm, to address, amount int64) {
	if amount <= 0 {
		panic("transfer: amount must be positive")
	}
	if a.Balance < amount {
		panic("transfer: insufficient balance")
	}
	a.Balance -= amount
	banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(
		cur.Address(),
		to,
		chain.Coins{{Denom: "ugnot", Amount: amount}},
	)
}

// Send is the intended entry point: it acts on the caller's own account.
func Send(cur realm, to address, amount int64) {
	caller := cur.Previous().Address()
	acct := accounts[caller]
	if acct == nil {
		panic("send: no account")
	}
	acct.Transfer(cross(cur), to, amount)
}

func BalanceOf(addr address) int64 {
	if acct := accounts[addr]; acct != nil {
		return acct.Balance
	}
	return 0
}

func Till() int64 {
	return banker.NewReadonlyBanker().GetCoin(chain.PackageAddress(pkgPath), "ugnot")
}

func Render(path string) string {
	out := "# The Counting House\n\n"
	out += "A deposit ledger. Balances are held by this realm.\n\n"
	out += "> Exhibit 2, deliberately vulnerable: the getter returns a pointer "
	out += "into live state. See the Gno security guide, section 5.1.\n\n"
	out += "## Accounts\n\n"
	for _, o := range owners {
		out += "- `" + o.String() + "` " + strconv.FormatInt(accounts[o].Balance, 10) + " ugnot\n"
	}
	return out
}
