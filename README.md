# Imperial Database

[![CI](https://github.com/KylesWilliams/imperial-database/actions/workflows/tests.yml/badge.svg)](https://github.com/KylesWilliams/imperial-database/actions)

**v0.4.0 development preview · MIT · GLua / SQLite / optional MySQLOO**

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

A missing key returns nil without an error. Query failure returns nil and an error message. Keys and values are bounded strings. The adapter contract is SQLite-specific; Nested transactions, async queues and relational query builders are not implemented. Never use this to store passwords or secrets without appropriate safeguards. SQLite calls are synchronous; test workload costs.

Run `lua5.1 tests/test_kv.lua`. Tests use a mock adapter, not actual SQLite or GMod. CI configured; engine verification pending. No private Imperial server data included.

## Atomic batches (SQLite)

`store:batch({{kind="set",key="a",value="1"},{kind="delete",key="b"}})` validates up to 100 operations before opening a synchronous `BEGIN IMMEDIATE` transaction, then commits or attempts rollback on failure. Returns true or nil and an error. Do not call inside another transaction; this API assumes exclusive ownership of the SQLite transaction until it returns. Rollback failures require inspection. Only mocked adapter behavior is tested; validate actual engine transaction behavior before using important data.

## Schema migrations (SQLite)

Server-side only:
```lua
local result, err = ImperialDatabase.MigrateSQLite("demo_schema", {
    {version=1, statements={"CREATE TABLE demo_items (id INTEGER PRIMARY KEY)"}},
    {version=2, statements={"ALTER TABLE demo_items ADD COLUMN title TEXT"}}
})
assert(result, err)
print(result.version, result.applied)
```
Each version is applied with its version record in one transaction. Already applied versions are skipped. Keep lists append-only, contiguous and immutable after deployment; this preview does not checksum historical SQL. SQL must be trusted, static developer-authored single statements. The verb check is not a SQL sandbox; never pass user input into migration definitions. Use a disposable database first and back up before migrations. A later failed migration does not undo earlier committed versions. MySQL migrations remain planned; actual SQLite engine testing is pending.

## Optional MySQL adapter (MySQLOO 9)

Install a compatible MySQLOO module separately. Supply an already connected, server-owned database object; credentials, TLS, connection setup and shutdown remain the caller's responsibility. Use a separate disposable database during tests.

```lua
ImperialDatabase.MySQL(db, "example", function(store, err)
    if not store then print(err) return end
    local accepted, why = store:set("greeting","hello",function(ok, errorMessage)
        if not ok then print(errorMessage) return end
        store:get("greeting", function(value, readError)
            print(value, readError)
        end)
    end)
    if not accepted then print(why) end
end)
```

Async set/get/delete use bound strings, binary keys and InnoDB. A successful immediate return means a query was accepted for starting, not committed; await callbacks. Rejected requests return false and an error without a callback. Missing keys return nil without error. Driver failures are sanitized. At most 64 pending queries per store; callbacks must be synchronous and short. No automatic retries, connection manager, timeouts, cross-store transaction ownership, MySQL migrations or batch API. A stalled driver can occupy slots until it reports completion. Do not expose this API directly to clients. Mock tests do not establish actual MySQL/GMod compatibility.

MySQLOO API reference: https://github.com/FredyH/MySQLOO
