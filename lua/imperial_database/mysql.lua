-- Async MySQLOO 9 key-value adapter. Connection lifecycle belongs to the caller.
local M={}
local function validString(v,max,nonempty)
    return type(v)=="string" and #v<=max and (not nonempty or #v>0) and not v:find("%z")
end
function M.open(db,namespace,callback)
    assert(db~=nil,"connected MySQLOO database required")
    assert(type(namespace)=="string" and #namespace<=40 and namespace:match("^[a-z][a-z0-9_]*$"),"invalid namespace")
    assert(type(callback)=="function","callback required")
    local name="imperial_kv_"..namespace
    local pending=0
    local ready=false
    local store={}
    local function run(statement,params,done)
        assert(type(done)=="function","callback required")
        if pending>=64 then return false,"pending query limit" end
        pending=pending+1
        local finished=false
        local function finish(ok,rows,err)
            if finished then return end
            finished=true
            pending=pending-1
            local success=pcall(done,ok,rows,err)
            if not success and ErrorNoHalt then ErrorNoHalt("[ImperialDatabase] MySQL callback failed\n") end
        end
        local ok=pcall(function()
            local q
            if #params==0 then q=db:query(statement)
            else
                q=db:prepare(statement)
                for i,value in ipairs(params) do q:setString(i,value) end
            end
            q.onSuccess=function(_,rows) finish(true,rows,nil) end
            -- Do not expose driver errors, SQL or bound values to logs.
            q.onError=function() finish(false,nil,"MySQL query failed") end
            q.onAborted=function() finish(false,nil,"MySQL query aborted") end
            q:start()
        end)
        if not ok then finish(false,nil,"MySQL query could not start") end
        return true
    end
    local function check(k,done)
        assert(validString(k,128,true),"invalid key")
        assert(type(done)=="function","callback required")
        if not ready then return false,"store not ready" end
        return true
    end
    function store:set(k,v,done)
        assert(validString(v,65536,false),"invalid value")
        local ok,err=check(k,done)
        if not ok then return false,err end
        return run("INSERT INTO "..name.." (k,v) VALUES (?,?) ON DUPLICATE KEY UPDATE v=VALUES(v)",{k,v},function(success,_,why) done(success,why) end)
    end
    function store:get(k,done)
        local ok,err=check(k,done)
        if not ok then return false,err end
        return run("SELECT v FROM "..name.." WHERE k=? LIMIT 1",{k},function(success,rows,why)
            if not success then done(nil,why); return end
            done(rows and rows[1] and rows[1].v or nil,nil)
        end)
    end
    function store:delete(k,done)
        local ok,err=check(k,done)
        if not ok then return false,err end
        return run("DELETE FROM "..name.." WHERE k=?",{k},function(success,_,why) done(success,why) end)
    end
    function store:pendingCount() return pending end
    run("CREATE TABLE IF NOT EXISTS "..name.." (k VARBINARY(128) PRIMARY KEY, v MEDIUMBLOB NOT NULL) ENGINE=InnoDB",{},function(ok,_,err)
        ready=ok
        if ok then callback(store,nil) else callback(nil,err) end
    end)
end
return M
