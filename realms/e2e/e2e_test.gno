package main

import (
	"chain"
	"chain/banker"
	"testing"

	"gno.land/r/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/attacker"
	"gno.land/r/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/hook"
	"gno.land/r/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/hookfix"
	"gno.land/r/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/ledger"
	"gno.land/r/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/ledgerfix"
	"gno.land/r/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/tavern"
	"gno.land/r/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/tavernfix"
	"gno.land/r/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/tellerfix"
)

const base = "gno.land/r/g1mmvktva23ehex85f9w85vqddsdlzr7h5dq94dq/"

const (
	e2ePath       = base + "e2e"
	tavernPath    = base + "tavern"
	tavernFixPath = base + "tavernfix"
	ledgerPath    = base + "ledger"
	ledgerFixPath = base + "ledgerfix"
	hookPath      = base + "hook"
	hookFixPath   = base + "hookfix"
	tellerPath    = base + "teller"
	tellerFixPath = base + "tellerfix"
	loot          = int64(5_000_000)
)

var (
	patron = address("g1dmt3sa5ucvecxuhf3j6ne5r0e3z4x7h6c03xc0")
	thief  = address("g1akeqsvhucjt8gf5yupyzjxsjd29wv8fayng37r")
)

// depositInto funds an exhibit through its own deposit path and credits patron.
// The e2e realm is the sender; SetOriginSend mirrors a user transaction.
func depositInto(cur realm, pkgPath string) {
	e2eAddr := chain.PackageAddress(e2ePath)
	coins := chain.Coins{{Denom: "ugnot", Amount: loot}}
	testing.IssueCoins(e2eAddr, coins)
	banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(e2eAddr, chain.PackageAddress(pkgPath), coins)

	testing.SetRealm(testing.NewUserRealm(patron))
	testing.SetOriginSend(coins)
	switch pkgPath {
	case tavernPath:
		tavern.Deposit(cross(cur))
	case tavernFixPath:
		tavernfix.Deposit(cross(cur))
	case ledgerPath:
		ledger.Deposit(cross(cur))
	case ledgerFixPath:
		ledgerfix.Deposit(cross(cur))
	case hookPath:
		hook.Deposit(cross(cur))
	case hookFixPath:
		hookfix.Deposit(cross(cur))
	}
	testing.SetOriginSend(nil)
}

func balanceOf(addr address) int64 {
	return banker.NewReadonlyBanker().GetCoin(addr, "ugnot")
}

// ---- Exhibit 1 -------------------------------------------------------------

func TestForgedClaimDrainsTheTab(cur realm, t *testing.T) {
	depositInto(cur, tavernPath)
	if got := tavern.TabOf(patron); got != loot {
		t.Fatalf("tab after deposit: got %d, want %d", got, loot)
	}

	testing.SetRealm(testing.NewUserRealm(thief))
	attacker.Rob(cross(cur), patron, loot)

	if got := balanceOf(thief); got != loot {
		t.Fatalf("thief balance: got %d, want %d", got, loot)
	}
	if got := tavern.TabOf(patron); got != 0 {
		t.Fatalf("patron tab after theft: got %d, want 0", got)
	}
	if got := tavern.Till(); got != 0 {
		t.Fatalf("tavern till after theft: got %d, want 0", got)
	}
}

func TestPatchedTavernRefuses(cur realm, t *testing.T) {
	depositInto(cur, tavernFixPath)

	testing.SetRealm(testing.NewUserRealm(thief))
	if r := revive(func() { attacker.TryPatched(cross(cur), 1) }); r == nil {
		t.Fatalf("patched tavern did not panic")
	}
	if got := tavernfix.TabOf(patron); got != loot {
		t.Fatalf("patron tab in patched tavern: got %d, want %d", got, loot)
	}
}

// ---- Exhibit 2 -------------------------------------------------------------

func TestBorrowedPointerDrainsAccount(cur realm, t *testing.T) {
	depositInto(cur, ledgerPath)
	if got := ledger.BalanceOf(patron); got != loot {
		t.Fatalf("balance after deposit: got %d, want %d", got, loot)
	}

	testing.SetRealm(testing.NewUserRealm(thief))
	attacker.RobPointer(cross(cur), patron, loot)

	if got := balanceOf(thief); got != loot {
		t.Fatalf("thief balance: got %d, want %d", got, loot)
	}
	if got := ledger.BalanceOf(patron); got != 0 {
		t.Fatalf("patron balance after theft: got %d, want 0", got)
	}
	if got := ledger.Till(); got != 0 {
		t.Fatalf("ledger till after theft: got %d, want 0", got)
	}
}

func TestPatchedLedgerRefuses(cur realm, t *testing.T) {
	depositInto(cur, ledgerFixPath)

	testing.SetRealm(testing.NewUserRealm(thief))
	if r := revive(func() { attacker.TryPointer(cross(cur), 1) }); r == nil {
		t.Fatalf("patched ledger did not panic")
	}
	if got := ledgerfix.BalanceOf(patron); got != loot {
		t.Fatalf("patron balance in patched ledger: got %d, want %d", got, loot)
	}
	if v := ledgerfix.AccountOf(patron); v.Balance != loot {
		t.Fatalf("account view: got %d, want %d", v.Balance, loot)
	}
}

// ---- Exhibit 3 -------------------------------------------------------------

func TestCallbackLaundersAuthority(cur realm, t *testing.T) {
	depositInto(cur, hookPath)
	if got := hook.Owner(); got != patron {
		t.Fatalf("owner after deposit: got %s, want %s", got, patron)
	}

	testing.SetRealm(testing.NewUserRealm(thief))
	attacker.RobHook(cross(cur), thief)

	if got := balanceOf(thief); got != loot {
		t.Fatalf("thief balance: got %d, want %d", got, loot)
	}
	if got := balanceOf(chain.PackageAddress(hookPath)); got != 0 {
		t.Fatalf("vault balance after theft: got %d, want 0", got)
	}
	if got := hook.Owner(); got != chain.PackageAddress(base+"attacker") {
		t.Fatalf("owner after theft: got %s, want the attacker realm", got)
	}
}

func TestPatchedHookRefuses(cur realm, t *testing.T) {
	depositInto(cur, hookFixPath)

	testing.SetRealm(testing.NewUserRealm(thief))
	if r := revive(func() { attacker.TryHook(cross(cur)) }); r == nil {
		t.Fatalf("patched hook did not panic")
	}
	if got := hookfix.Owner(); got != patron {
		t.Fatalf("owner in patched vault: got %s, want %s", got, patron)
	}
	if got := balanceOf(chain.PackageAddress(hookFixPath)); got != loot {
		t.Fatalf("patched vault balance: got %d, want %d", got, loot)
	}
}

// ---- Exhibit 4 -------------------------------------------------------------

func TestForgedTellerMintsCredit(cur realm, t *testing.T) {
	testing.IssueCoins(chain.PackageAddress(tellerPath), chain.Coins{{Denom: "ugnot", Amount: loot}})

	testing.SetRealm(testing.NewUserRealm(thief))
	attacker.RobTeller(cross(cur), loot)

	if got := balanceOf(thief); got != loot {
		t.Fatalf("thief balance: got %d, want %d", got, loot)
	}
	if got := balanceOf(chain.PackageAddress(tellerPath)); got != 0 {
		t.Fatalf("desk balance after theft: got %d, want 0", got)
	}
}

func TestPatchedTellerRefuses(cur realm, t *testing.T) {
	testing.IssueCoins(chain.PackageAddress(tellerFixPath), chain.Coins{{Denom: "ugnot", Amount: loot}})

	testing.SetRealm(testing.NewUserRealm(thief))
	if r := revive(func() { attacker.TryTeller(cross(cur), loot) }); r == nil {
		t.Fatalf("patched desk did not panic")
	}
	if got := tellerfix.CreditOf(thief); got != 0 {
		t.Fatalf("credit in patched desk: got %d, want 0", got)
	}
	if got := balanceOf(chain.PackageAddress(tellerFixPath)); got != loot {
		t.Fatalf("patched desk balance: got %d, want %d", got, loot)
	}
}
