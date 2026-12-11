local _, M = ...
-- Lowest checkout cost from this snapshot, in copper. Stacks indivisible for
-- item listings; commodity listings can be bought in partial quantities.
local function checkout(book, need)
    if book.commodity then
        local total = 0
        for _, lot in ipairs(book.lots) do
            local take = math.min(need, lot[1])
            total, need = total + take * lot[2], need - take
            if need == 0 then return total end
        end
    elseif need == 1 then
        local best
        for _, lot in ipairs(book.lots) do
            if not best or lot[2] < best then best = lot[2] end
        end
        return best
    else
        -- Saturating 0/1 knapsack: quantity >= need all lands at need.
        local dp = {[0] = 0}
        for _, lot in ipairs(book.lots) do
            for have = need - 1, 0, -1 do
                if dp[have] then
                    local n = math.min(need, have + lot[1])
                    local cost = dp[have] + lot[2]
                    if not dp[n] or cost < dp[n] then dp[n] = cost end
                end
            end
        end
        return dp[need]
    end
end
-- Each completed search replaces the book. Its quotes stay valid until then.
function M.quote(book, need)
    if need == 0 then return 0 end
    if not book then return nil end
    if book.unit then return book.unit * need end
    book.quotes = book.quotes or {}
    local price = book.quotes[need]
    if price == nil and book.lots then
        price = checkout(book, need) or false
        book.quotes[need] = price
    end
    return price or nil
end
local upper = {"А","Б","В","Г","Д","Е","Ё","Ж","З","И","Й","К","Л","М","Н","О","П","Р","С","Т","У","Ф","Х","Ц","Ч","Ш","Щ","Ъ","Ы","Ь","Э","Ю","Я"}
local lower = {"а","б","в","г","д","е","е","ж","з","и","й","к","л","м","н","о","п","р","с","т","у","ф","х","ц","ч","ш","щ","ъ","ы","ь","э","ю","я"}
local fold = {}
for i, letter in ipairs(upper) do fold[letter]=lower[i] end
fold["ё"]="е"
function M.fold(text)
    return (string.lower(text or ""):gsub("[\208-\209][\128-\191]",fold))
end
local function orderPrice(a,b,desc,tie)
    if a==b then return tie end
    if a==nil then return false end
    if b==nil then return true end
    if desc then return a>b end
    return a<b
end
function M.bagCounts(api, firstBag, lastBag, crates, tracked)
    local found, known={},tracked or {}
    if not api or not api.GetContainerNumSlots or not api.GetContainerItemInfo then return found end
    if not tracked then
        for _,crate in ipairs(crates) do
            known[crate[1]]=true
            for _,opt in ipairs(crate[5]) do known[opt[1]]=true end
        end
    end
    for bag=firstBag,lastBag do
        local slots=api.GetContainerNumSlots(bag) or 0
        for slot=1,slots do
            local item=api.GetContainerItemInfo(bag,slot)
            if item and known[item.itemID] then
                found[item.itemID]=(found[item.itemID] or 0)+(item.stackCount or 1)
            end
        end
    end
    return found
end
-- Status is session-local. A turn-in event can precede the quest flag update.
local questFlags, turnedIn={},{}
function M.refreshQuestFlags(questID)
    questFlags={}
    if questID then turnedIn[questID]=true end
end
function M.writState(entry)
    if not entry.rep then return end
    local id=entry.questID
    if turnedIn[id] then return "completed" end
    if not questFlags[id] then
        local read=C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
        local state="unknown"
        if type(read)=="function" then
            local ok,value=pcall(read,id)
            if ok and type(value)=="boolean" then state=value and "completed" or "available" end
        end
        questFlags[id]=state
    end
    return questFlags[id]
end
function M.canPlan(entry)
    return not entry.rep or M.writState(entry)=="available"
end
-- The catalogue is static. Normalize names and locations once per locale.
local indexes = {}
local function searchEntry(crate, locale)
    indexes[locale] = indexes[locale] or {}
    local entry = indexes[locale][crate]
    if entry then return entry end
    local label = crate[locale]
    local short = crate.delivery and label or label:match(": (.+)$") or label
    local searchable = label
    if crate.questID then
        local item = crate.delivery or crate[5][1]
        searchable = table.concat({label, item[locale], M.turnInText(crate, locale) or ""}, "\n")
    end
    for _, opt in ipairs(crate[5]) do searchable = searchable .. "\n" .. opt[locale] end
    entry = {short=short, key=M.fold(short), text=M.fold(searchable)}
    indexes[locale][crate] = entry
    return entry
end
function M.rank(crates, books, level, sortBy, desc, locale, search, owned, inventory, readyOnly, characterLevel)
    locale=locale or 3
    local rows={}
    local q=M.fold(search):match("^%s*(.-)%s*$")
    for _,crate in ipairs(crates) do
        local entry=searchEntry(crate,locale)
        local inBags=owned and owned[crate[1]]
        local matches=q=="" or entry.text:find(q,1,true) or (crate.questID and tostring(crate.questID)==q)
        if (not owned or inBags) and crate[2]<=level and matches then
            local counts=inventory or owned or {}
            local haveBox=counts[crate[1]] or 0
            local marketBox=M.quote(books[crate[1]],1)
            local box=inBags and 0 or marketBox
            local missingBox=haveBox>0 and 0 or marketBox
            local ready, cheapestMissing, missingOption=0,nil,nil
            local allMat,options=true,{}
            for _,opt in ipairs(crate[5]) do
                local book=books[opt[1]]
                if not book or book.uncertain then allMat=false end
                local have=counts[opt[1]] or 0
                local missing=math.max(0,opt[2]-have)
                local buy=M.quote(book,missing)
                local shortfall=buy and missingBox and buy+missingBox
                if shortfall and (not cheapestMissing or shortfall<cheapestMissing) then cheapestMissing,missingOption=shortfall,opt end
                ready=ready+math.floor(have/opt[2])
                options[#options+1]={opt=opt,price=M.quote(book,opt[2]),checked=book~=nil,
                    have=have,missing=missing,shortfall=shortfall,market=marketBox and M.quote(book,opt[2]) and marketBox+M.quote(book,opt[2])}
            end
            table.sort(options,function(a,b)
                return orderPrice(a.price,b.price,false,a.opt[1]<b.opt[1])
            end)
            local first=options[1]
            local best,matCost
            if first and first.price then best,matCost=first.opt,first.price end
            local readyCount=crate.delivery and haveBox or math.min(haveBox,ready)
            local writState=M.writState(crate)
            if writState then
                readyCount=writState=="available" and crate[2]<=(characterLevel or level) and math.min(1,readyCount) or 0
            end
            if not readyOnly or readyCount>0 then
                local complete=allMat and books[crate[1]]~=nil and not books[crate[1]].uncertain
                local repCost
                if complete and crate.rep and marketBox and matCost then repCost=(marketBox+matCost)*100/crate.rep end
                rows[#rows+1]={crate=crate,box=box,best=best,mat=matCost,options=options,repCost=repCost,writState=writState,
                    label=entry.short,key=entry.key,owned=inBags,haveBox=haveBox,ready=readyCount,
                    missingOption=missingOption,shortfall=crate.delivery and missingBox or cheapestMissing,
                    market=crate.delivery and marketBox or marketBox and matCost and marketBox+matCost,
                    total=crate.delivery and box or box and matCost and box+matCost or nil,allMat=allMat,all=complete}
            end
        end
    end
    table.sort(rows,function(a,b)
        local tie
        if a.key==b.key then tie=a.crate[1]<b.crate[1]
        else tie=a.key<b.key end
        if sortBy=="name" then
            if desc and a.key~=b.key then return a.key>b.key end
            return tie
        end
        local k=sortBy=="rep" and "repCost" or sortBy=="fill" and "mat" or sortBy=="shortfall" and "shortfall" or "market"
        return orderPrice(a[k],b[k],desc,tie)
    end)
    return rows
end
function M.visible(rows, expanded, sortBy)
    local result={}
    for _,row in ipairs(rows) do
        result[#result+1]={row=row}
        if expanded[row.crate[1]] then
            for _,option in ipairs(row.options) do
                result[#result+1]={row=row,option=option}
            end
        end
    end
    return result
end

-- Allocate an explicitly selected plan atomically. A failed line consumes nothing.
function M.allocate(plan, inventory)
    local remaining, results={},{}
    for id,n in pairs(inventory) do remaining[id]=n end
    for i,line in ipairs(plan) do
        local entry,option,n=line.entry,line.option,line.count or 1
        local required={[entry[1]]=n}
        if option then required[option[1]]=(required[option[1]] or 0)+option[2]*n end
        local enough=n>0 and n==math.floor(n) and (entry.delivery or option~=nil)
        for id,qty in pairs(required) do if (remaining[id] or 0)<qty then enough=false end end
        if enough then for id,qty in pairs(required) do remaining[id]=remaining[id]-qty end end
        results[i]=not not enough
    end
    return results,remaining
end
