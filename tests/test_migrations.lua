local DB=dofile("lua/imperial_database/kv.lua")
local version,saved,active=0,0,false
local changes,oldChanges=0,0
local fail=false
local adapter={
    quote=function(v) return "'"..v.."'" end,
    query=function(q)
        if q=="BEGIN IMMEDIATE" then assert(not active); active=true; saved=version; oldChanges=changes
        elseif q=="COMMIT" then assert(active); active=false
        elseif q=="ROLLBACK" then assert(active); active=false; version=saved; changes=oldChanges
        elseif q:match("^SELECT version") then
            assert(active)
            if version>0 then return {{version=tostring(version)}} end
        elseif q:match("^INSERT OR REPLACE INTO imperial_schema_versions") then
            assert(active); version=tonumber(q:match(",(%d+)%)$"))
        elseif q:match("^CREATE TABLE IF NOT EXISTS imperial_schema_versions") then
            return
        else
            assert(active)
            if fail and q=="ALTER TABLE fixture ADD COLUMN failed TEXT" then return false,"mock failure" end
            changes=changes+1
        end
    end
}
local migrations={
    {version=1,statements={"CREATE TABLE fixture (id INTEGER)"}},
    {version=2,statements={"ALTER TABLE fixture ADD COLUMN title TEXT"}}
}
local result=assert(DB.migrate(adapter,"test",migrations))
assert(result.version==2 and result.applied==2 and changes==2)
result=assert(DB.migrate(adapter,"test",migrations))
assert(result.applied==0 and changes==2)
migrations[3]={version=3,statements={"UPDATE fixture SET title='x'","ALTER TABLE fixture ADD COLUMN failed TEXT"}}
fail=true
local value,err=DB.migrate(adapter,"test",migrations)
assert(value==nil and err=="mock failure" and version==2 and changes==2 and not active)
fail=false
assert(DB.migrate(adapter,"test",migrations).version==3)
assert(not DB.migrate(adapter,"test",{}))
assert(not pcall(function() DB.migrate(adapter,"test",{{version=2,statements={"DROP TABLE fixture"}}}) end))
assert(not pcall(function() DB.migrate(adapter,"test",{{version=1,statements={"COMMIT"}}}) end))
print("Mocked migration tests passed")
