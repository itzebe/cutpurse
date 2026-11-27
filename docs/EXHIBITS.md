# The exhibits

Each exhibit is a complete realm plus the patched twin that refuses the same
call. The exploit is executed by `realms/e2e`, so every claim here is backed by
a passing assertion rather than a reading of the source.

Common shape: the exhibit holds coins at its own realm address, the patron
funds it through the exhibit's own `Deposit` path, and the attacker realm is
called by an ordinary user with no role and no key.

---

## 1. The forged claim — `tavern` / `tavernfix`

**Class.** Guide §5.6: taking the caller's identity from an argument instead of
the live call frame.

```go
// tavern
func PayTab(cur realm, patron address, keeper address, amount int64) {
    if tabs[patron] < amount { panic("paytab: tab too small") }
    tabs[patron] -= amount
    banker.NewBanker(banker.BankerTypeRealmSend, cur).
        SendCoins(cur.Address(), keeper, chain.Coins{{"ugnot", amount}})
}
```

`patron` is whatever the caller says it is, and `keeper` is wherever the caller
wants the money to go.

**Exploit.** The attacker realm settles the patron's tab and names itself as the
keeper:

```go
func Rob(cur realm, patron address, amount int64) {
    tavern.PayTab(cross(cur), patron, cur.Previous().Address(), amount)
}
```

**Result.** The patron's tab drops to zero, the tavern's balance drops to zero,
and the caller's balance rises by the full tab.

**Patch.** `tavernfix.PayTab` has no patron argument at all:

```go
patron := cur.Previous().Address()
```

The attacker's call now settles the attacker's own (empty) tab and panics.

---

## 2. The borrowed key — `ledger` / `ledgerfix`

**Class.** Guide §5.1: a getter returns a pointer into live state, and the type
has an exported method that writes its receiver.

```go
func AccountOf(addr address) *Account { return accounts[addr] }

func (a *Account) Transfer(cur realm, to address, amount int64) {
    a.Balance -= amount                    // receiver write
    banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(cur.Address(), to, ...)
}
```

Borrow rule #2 borrows `m.Realm` back to the realm that owns the receiver, so
the write commits and the realm pays out.

**Exploit.**

```go
func RobPointer(cur realm, victim address, amount int64) {
    ledger.AccountOf(victim).Transfer(cross(cur), cur.Previous().Address(), amount)
}
```

**Result.** The victim's balance goes to zero, the ledger's balance goes to
zero, and the caller is paid.

**Patch.** `ledgerfix.AccountOf` returns an `AccountView` copy with no methods
that write, and the only money path is `Send`, which reads the caller from the
frame.

---

## 3. The helpful hook — `hook` / `hookfix`

**Class.** Guide §5.3: a realm invokes a caller-supplied function while holding
its own `m.Realm`. A **top-level `/p/` function** triggers no borrow rule, so it
runs with the victim's authority and can write through a `/p/`-typed receiver
that lives in the victim's storage.

```go
// hook
var box = &vaultbox.Box{}

func ApplyHook(cur realm, fn func(any, address)) {
    fn(box, cur.Previous().Address())
}
```

**Exploit.** The attacker supplies `evil.Take`, a top-level `/p/` function:

```go
func Take(state any, who address) {
    state.(*vaultbox.Box).SetOwner(who)
}
```

```go
func RobHook(cur realm, to address) {
    hook.ApplyHook(cross(cur), evil.Take)
    hook.Withdraw(cross(cur), to)
}
```

**Result.** The vault's owner becomes the attacker realm, and the vault pays its
whole balance to the caller. The vault's `Withdraw` guard is not bypassed — it
is satisfied, because the vault itself ran the attacker's code as itself.

**Patch.** `hookfix` has no hook. Its `SetOwner` still refuses anything that is
not a self-call, and with no callback there is no way to make one.

---

## 4. The fake teller — `teller` / `tellerfix`

**Class.** Guide §5.4: trusting an interface value without a canonical-type
check.

```go
type Teller interface {
    BalanceOf(addr address) int64
    Charge(addr address, amount int64)
}

func Draw(cur realm, t Teller, amount int64) {
    if t.BalanceOf(caller) < amount { panic(...) }
    t.Charge(caller, amount)
    credit[caller] += amount
}
```

**Exploit.** The attacker passes a `Teller` that reports a billion ugnot and
charges nothing, then cashes the credit out of the desk's own balance.

**Result.** The desk pays out coins it never received.

**Patch.** `tellerfix` accepts only `*teller`, its own unexported type, and the
assertion rejects the attacker's type. Embedding cannot pass it: an embedded
interface promotes methods but does not change the dynamic type.

---

## Running the suite

```sh
gno test ./realms/e2e -v
```

The suite funds each exhibit through its own deposit path, switches identity
with `testing.SetRealm`, executes the attack, asserts balances, then runs the
same intent against the patched twin and asserts the panic.
