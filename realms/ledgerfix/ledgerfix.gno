// Package ledgerfix is the patched twin of exhibit 2: the getter returns a
// copy, and the only way to move money is the caller-scoped Send entry point.
package ledgerfix

import (
	"chain"
	"chain/banker"
	"chain/runtime/unsafe"
	"strconv"
)

const pkgPath = "gno.land/r/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/ledgerfix"

// AccountView is a copy. It carries no methods that write.
type AccountView struct {
	Owner   address
	Balance int64
}

type account struct {
	owner   address
	balance int64
}

var accounts = map[address]*account{}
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
		acct = &account{owner: caller}
		accounts[caller] = acct
		owners = append(owners, caller)
	}
	acct.balance += sent[0].Amount
}

// AccountOf returns a copy of the account, never a pointer into state.
func AccountOf(addr address) AccountView {
	if acct := accounts[addr]; acct != nil {
		return AccountView{Owner: acct.owner, Balance: acct.balance}
	}
	return AccountView{}
}

// Send moves coins out of the CALLER's account only.
func Send(cur realm, to address, amount int64) {
	if amount <= 0 {
		panic("send: amount must be positive")
	}
	caller := cur.Previous().Address()
	acct := accounts[caller]
	if acct == nil || acct.balance < amount {
		panic("send: insufficient balance")
	}
	acct.balance -= amount
	banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(
		cur.Address(),
		to,
		chain.Coins{{Denom: "ugnot", Amount: amount}},
	)
}

func BalanceOf(addr address) int64 {
	if acct := accounts[addr]; acct != nil {
		return acct.balance
	}
	return 0
}

func Till() int64 {
	return banker.NewReadonlyBanker().GetCoin(chain.PackageAddress(pkgPath), "ugnot")
}

func Render(path string) string {
	out := "# The Counting House (sealed)\n\n"
	out += "The patched exhibit. Getters return copies; money moves only from the caller's own account.\n\n"
	out += "## Accounts\n\n"
	for _, o := range owners {
		out += "- `" + o.String() + "` " + strconv.FormatInt(accounts[o].balance, 10) + " ugnot\n"
	}
	return out
}
