local _, M = ...
local entries, labels = {}, {}
for _,catalog in ipairs({M.crates,M.quests}) do
    for _,entry in ipairs(catalog) do
        entries[entry[1]]=entry
        labels[entry[1]]=entry
        for _,option in ipairs(entry[5]) do labels[option[1]]=option end
    end
end
M.shoppingEntries=entries
M.itemLabels=labels

-- Pin the chosen recipe so price changes cannot silently change the shopping list.
function M.pickOption(entry,id)
    for _,option in ipairs(entry[5]) do
        if option[1]==id then return option end
    end
    return entry[5][1]
end

function M.restoreShopping(saved)
    local clean={}
    if type(saved)=="table" then
        for id,pick in pairs(saved) do
            local entry=entries[id]
            if entry and type(pick)=="table" and type(pick.count)=="number"
                and pick.count>=1 and pick.count<math.huge and pick.count==math.floor(pick.count) then
                local option=M.pickOption(entry,pick.option)
                clean[id]={count=entry.rep and 1 or pick.count,option=option and option[1]}
            end
        end
    end
    return clean
end

function M.shoppingList(selection,bags,prices,locale)
    local result={entries={},items={},needs={},count=0,total=0}
    local function requireItem(id,n,bound)
        local line=result.needs[id]
        if not line then
            line={id=id,name=labels[id][locale],need=0,have=bags[id] or 0,bound=bound}
            result.needs[id]=line
            result.items[#result.items+1]=line
        end
        line.need=line.need+n
    end
    for id,pick in pairs(selection) do
        local entry=entries[id]
        if M.canPlan(entry) then
            local count=entry.rep and 1 or pick.count
            local option=M.pickOption(entry,pick.option)
            result.count=result.count+count
            result.entries[#result.entries+1]={id=id,name=entry[locale],option=option,count=count}
            requireItem(id,count,entry.bound)
            if option then requireItem(option[1],option[2]*count) end
        end
    end
    for _,item in ipairs(result.items) do
        item.missing=math.max(0,item.need-item.have)
        local book=prices[item.id]
        if item.missing==0 then item.cost=0
        elseif not item.bound and book and not book.uncertain then item.cost=M.quote(book,item.missing) end
        if result.total and item.cost then result.total=result.total+item.cost else result.total=nil end
    end
    local function byName(a,b) return a.name<b.name or (a.name==b.name and a.id<b.id) end
    table.sort(result.entries,byName)
    table.sort(result.items,byName)
    return result
end
