-- Adapter contract: query(statement) -> rows or nil, false on error; quote(value) -> SQL literal.
local DB={}
DB.version="0.3.0"
function DB.open(adapter, namespace)
    assert(type(adapter)=="table" and type(adapter.query)=="function" and type(adapter.quote)=="function","invalid adapter")
    assert(type(namespace)=="string" and #namespace<=40 and namespace:match("^[a-z][a-z0-9_]*$"),"invalid namespace")
    local name="imperial_kv_"..namespace
    local function run(statement)
        local result,err=adapter.query(statement)
        if result==false then return nil,err or "database query failed" end
        return true,result
    end
    local ok,err=run("CREATE TABLE IF NOT EXISTS "..name.." (k TEXT PRIMARY KEY NOT NULL, v TEXT NOT NULL)")
    if not ok then return nil,err end
    local store={}
    local function key(k) assert(type(k)=="string" and #k>0 and #k<=128 and not k:find("%z"),"invalid key"); return adapter.quote(k) end
    function store:set(k,v)
        assert(type(v)=="string" and #v<=65536 and not v:find("%z"),"invalid value")
        return run("INSERT OR REPLACE INTO "..name.." (k,v) VALUES ("..key(k)..","..adapter.quote(v)..")")
    end
    function store:get(k)
        local success,rows=run("SELECT v FROM "..name.." WHERE k="..key(k).." LIMIT 1")
        if not success then return nil,rows end
        return rows and rows[1] and rows[1].v or nil
    end
    function store:delete(k)
        return run("DELETE FROM "..name.." WHERE k="..key(k))
    end
    -- Batch is synchronous and owns its transaction. Do not nest in another transaction.
    function store:batch(operations)
        assert(type(operations)=="table" and #operations>0 and #operations<=100,"expected 1-100 operations")
        local length=#operations
        local entries=0
        for index in pairs(operations) do
            assert(type(index)=="number" and index%1==0 and index>=1 and index<=length,"expected dense operations array")
            entries=entries+1
        end
        assert(entries==length,"expected dense operations array")
        local statements={}
        for i,op in ipairs(operations) do
            assert(type(op)=="table","invalid operation")
            local k=key(op.key)
            if op.kind=="set" then
                assert(type(op.value)=="string" and #op.value<=65536 and not op.value:find("%z"),"invalid value")
                statements[i]="INSERT OR REPLACE INTO "..name.." (k,v) VALUES ("..k..","..adapter.quote(op.value)..")"
            elseif op.kind=="delete" then
                statements[i]="DELETE FROM "..name.." WHERE k="..k
            else error("unsupported operation") end
        end
        local ok,err=run("BEGIN IMMEDIATE")
        if not ok then return nil,err end
        local executed,success,failure=pcall(function()
            for _,statement in ipairs(statements) do
                local done,why=run(statement)
                if not done then return nil,why end
            end
            local committed,why=run("COMMIT")
            if not committed then return nil,why end
            return true
        end)
        if executed and success then return true end
        local rolled,rollbackOK=pcall(run,"ROLLBACK")
        if not rolled or not rollbackOK then return nil,"transaction failed; rollback also failed; inspect database state" end
        return nil,executed and failure or tostring(success)
    end
    return store
end
-- Trusted, append-only developer migrations. Not a client SQL endpoint.
-- Each migration runs in a separate SQLite transaction with its version record.
function DB.migrate(adapter, namespace, migrations)
    assert(type(adapter)=="table" and type(adapter.query)=="function" and type(adapter.quote)=="function","invalid adapter")
    assert(type(namespace)=="string" and #namespace<=40 and namespace:match("^[a-z][a-z0-9_]*$"),"invalid namespace")
    assert(type(migrations)=="table" and #migrations<=100,"invalid migration list")
    local function dense(t)
        local n=0
        for k in pairs(t) do
            assert(type(k)=="number" and k%1==0 and k>=1 and k<=#t,"expected dense array")
            n=n+1
        end
        assert(n==#t,"expected dense array")
    end
    dense(migrations)
    for version,entry in ipairs(migrations) do
        assert(type(entry)=="table" and entry.version==version,"versions must be contiguous from 1")
        assert(type(entry.statements)=="table" and #entry.statements>=1 and #entry.statements<=100,"invalid statements")
        dense(entry.statements)
        for _,statement in ipairs(entry.statements) do
            assert(type(statement)=="string" and #statement>0 and #statement<=65536 and not statement:find("%z"),"invalid statement")
            local verb=statement:match("^%s*(%a+)")
            -- Guard accidental transaction control; not a SQL sandbox.
            assert(verb and ({CREATE=true,ALTER=true,INSERT=true,UPDATE=true,DELETE=true,DROP=true})[verb:upper()],"unsupported migration statement")
        end
    end
    local function run(statement)
        local ok,rows,err=pcall(adapter.query,statement)
        if not ok then return nil,tostring(rows) end
        if rows==false then return nil,err or "query failed" end
        return true,rows
    end
    local tableName="imperial_schema_versions"
    local quoted=adapter.quote(namespace)
    local ok,err=run("CREATE TABLE IF NOT EXISTS "..tableName.." (namespace TEXT PRIMARY KEY NOT NULL, version INTEGER NOT NULL)")
    if not ok then return nil,err end
    local applied=0
    while true do
        ok,err=run("BEGIN IMMEDIATE")
        if not ok then return nil,err end
        local function rollback(reason)
            local clean=run("ROLLBACK")
            return nil,clean and reason or "migration failed and rollback failed; inspect database state"
        end
        local read,rows=run("SELECT version FROM "..tableName.." WHERE namespace="..quoted)
        if not read then return rollback(rows) end
        local current=0
        if rows and rows[1] then
            current=tonumber(rows[1].version)
            if not current or current<0 or current%1~=0 or current>100 then return rollback("invalid stored version") end
        end
        if current>#migrations then return rollback("database version newer than migration list") end
        if current==#migrations then
            ok,err=run("COMMIT")
            if not ok then return rollback(err) end
            return {version=current,applied=applied}
        end
        local nextVersion=current+1
        for _,statement in ipairs(migrations[nextVersion].statements) do
            ok,err=run(statement)
            if not ok then return rollback(err) end
        end
        ok,err=run("INSERT OR REPLACE INTO "..tableName.." (namespace,version) VALUES ("..quoted..","..nextVersion..")")
        if not ok then return rollback(err) end
        ok,err=run("COMMIT")
        if not ok then return rollback(err) end
        applied=applied+1
    end
end

return DB
