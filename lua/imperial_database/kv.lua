-- Adapter contract: query(statement) -> rows or nil, false on error; quote(value) -> SQL literal.
local DB={}
DB.version="0.2.0"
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
return DB
