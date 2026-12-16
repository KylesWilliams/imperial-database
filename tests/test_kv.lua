local DB=dofile("lua/imperial_database/kv.lua")
local statements={}
local fail=false
local adapter={
    quote=function(v) return "'"..v:gsub("'","''").."'" end,
    query=function(q)
        statements[#statements+1]=q
        if fail then return false,"mock error" end
        if q:match("^SELECT") then return {{v="hello"}} end
    end
}
local store=assert(DB.open(adapter,"example"))
assert(store:set("x'","hello"))
assert(statements[#statements]:find("'x'''",1,true))
assert(store:get("x'")=="hello")
assert(store:delete("x'"))
assert(not pcall(function() DB.open(adapter,"bad;drop") end))
assert(not pcall(function() store:set("k",string.char(0)) end))
fail=true
local value,err=store:get("x")
assert(value==nil and err=="mock error")
assert(not DB.open(adapter,"example"))
print("Database adapter tests passed")

fail=false
assert(store:batch({{kind="set",key="a",value="1"},{kind="delete",key="b"}}))
assert(statements[#statements-3]=="BEGIN IMMEDIATE" and statements[#statements]=="COMMIT")
local count=#statements
assert(not pcall(function() store:batch({{kind="set",key="a",value="1"},{kind="invalid",key="b"}}) end))
assert(#statements==count)
local previous=adapter.query
adapter.query=function(q)
    if q:match("^DELETE") then statements[#statements+1]=q; return false,"forced failure" end
    return previous(q)
end
local ok,why=store:batch({{kind="set",key="a",value="1"},{kind="delete",key="b"}})
assert(not ok and why=="forced failure" and statements[#statements]=="ROLLBACK")
adapter.query=previous
print("Batch transaction tests passed (mock adapter)")

local before=#statements
assert(not pcall(function() store:batch({[1]={kind="delete",key="a"},[3]={kind="delete",key="b"}}) end))
assert(#statements==before)
