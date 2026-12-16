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
