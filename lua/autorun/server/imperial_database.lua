ImperialDatabase=include("imperial_database/kv.lua")
function ImperialDatabase.SQLite(namespace)
    return ImperialDatabase.open({
        quote=function(value) return sql.SQLStr(value) end,
        query=function(statement)
            local result=sql.Query(statement)
            if result==false then return false,sql.LastError() end
            return result
        end
    },namespace)
end
