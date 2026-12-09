-- Run from the repository root. Read the actual tables in their TOC order.
local M={}
for _,file in ipairs({"Data","Quests","Locations"}) do
    assert(loadfile("ForeverCrateCosts/"..file..".lua"))("ForeverCrateCosts",M)
end
local function write(...)
    local cells={...}
    for _,value in ipairs(cells) do assert(not tostring(value):find("[\t\r\n]")) end
    print(table.concat(cells,"\t"))
end
write("entry_kind","entry_id","entry_en","entry_ru","entry_level","quest_id","turn_in_en",
    "turn_in_ru","bound","slot","role","item_id","quantity","item_label_en","item_label_ru")
for _,group in ipairs({M.crates,M.quests}) do
    for _,entry in ipairs(group) do
        local kind=group==M.crates and "crate" or entry.delivery and "delivery" or "writ"
        local function emit(slot,role,item)
            write(kind,entry[1],entry[3],entry[4],entry[2],entry.questID or "",
                M.turnInText(entry,3) or "",M.turnInText(entry,4) or "",
                entry.bound and 1 or 0,slot,role,item[1],item[2],item[3],item[4])
        end
        emit(0,kind,entry.delivery or {entry[1],1,entry[3],entry[4]})
        for i,item in ipairs(entry[5]) do emit(i,kind=="crate" and "fill" or "goods",item) end
    end
end
