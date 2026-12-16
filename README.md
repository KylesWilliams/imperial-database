# Imperial Database

[![CI](https://github.com/KylesWilliams/imperial-database/actions/workflows/tests.yml/badge.svg)](https://github.com/KylesWilliams/imperial-database/actions)

**v0.2.0 development preview · MIT · GLua / SQLite**

Server-side namespaced string key-value store using GMod's SQLite API. Validates table identifiers and quotes values with sql.SQLStr. Does not expose an arbitrary SQL endpoint to clients.

Copy to garrysmod/addons/imperial-database. In server-side code:

```lua
local store, err = ImperialDatabase.SQLite("example")
assert(store, err)
assert(store:set("greeting", "hello"))
local value, readError = store:get("greeting")
print(value, readError)
assert(store:delete("greeting"))
```

A missing key returns nil without an error. Query failure returns nil and an error message. Keys and values are bounded strings. The adapter contract is SQLite-specific; MySQL, migrations, nested transactions, async queues and relational query builders are not implemented. Never use this to store passwords or secrets without appropriate safeguards. SQLite calls are synchronous; test workload costs.

Run `lua5.1 tests/test_kv.lua`. Tests use a mock adapter, not actual SQLite or GMod. CI configured; engine verification pending. No private Imperial server data included.

## Atomic batches (SQLite)

`store:batch({{kind="set",key="a",value="1"},{kind="delete",key="b"}})` validates up to 100 operations before opening a synchronous `BEGIN IMMEDIATE` transaction, then commits or attempts rollback on failure. Returns true or nil and an error. Do not call inside another transaction; this API assumes exclusive ownership of the SQLite transaction until it returns. Rollback failures require inspection. Only mocked adapter behavior is tested; validate actual engine transaction behavior before using important data.
