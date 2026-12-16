local M=dofile("lua/imperial_database/mysql.lua")
local db={queries={}}
local function query(self,sql)
    local q={sql=sql,params={}}
    function q:setString(i,v) self.params[i]=v end
    function q:start() db.queries[#db.queries+1]=self end
    return q
end
db.query=query; db.prepare=query
local store,err
M.open(db,"test",function(s,e) store=s;err=e end)
assert(not store and #db.queries==1)
db.queries[1]:onSuccess({})
assert(store and not err)
local result
local function done(ok,e) result=ok;err=e end
assert(store:set("a'","b",done))
local q=db.queries[2]
assert(q.params[1]=="a'" and q.params[2]=="b" and not q.sql:find("a'",1,true))
assert(store:pendingCount()==1)
q:onSuccess({})
assert(result==true and store:pendingCount()==0)
q:onError("late duplicate")
assert(result==true and store:pendingCount()==0)
assert(store:get("a'",done))
db.queries[3]:onSuccess({{v="b"}})
assert(result=="b")
assert(store:delete("a'",done))
db.queries[4]:onError("secret")
assert(result==false and err=="MySQL query failed")
assert(store:pendingCount()==0)
for i=1,64 do assert(store:get("k",function() end)) end
assert(not store:get("k",done))
for i=5,68 do db.queries[i]:onAborted() end
assert(store:pendingCount()==0)
assert(not pcall(function() store:set("k",string.rep("v",65537),done) end))
assert(not pcall(function() M.open(db,"x;drop",done) end))
print("Mock MySQL prepared statements, failure and capacity tests passed")
