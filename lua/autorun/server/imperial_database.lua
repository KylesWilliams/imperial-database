ImperialDatabase=include("imperial_database/kv.lua")
local function sqliteAdapter()
    return {
        quote=function(value) return sql.SQLStr(value) end,
        query=function(statement)
            local result=sql.Query(statement)
            if result==false then return false,sql.LastError() end
            return result
        end
    }
end
function ImperialDatabase.SQLite(namespace)
    return ImperialDatabase.open(sqliteAdapter(),namespace)
end
function ImperialDatabase.MigrateSQLite(namespace,migrations)
    return ImperialDatabase.migrate(sqliteAdapter(),namespace,migrations)
end

local MySQL=include("imperial_database/mysql.lua")
ImperialDatabase.MySQL=MySQL.open
