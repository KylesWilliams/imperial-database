-- Adapter contract: query(statement) -> rows or nil, false on error; quote(value) -> SQL literal.
local DB={}
DB.version="0.1.0"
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
    return store
end
return DB
