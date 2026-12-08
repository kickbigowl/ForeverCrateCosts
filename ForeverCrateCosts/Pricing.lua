local _, M = ...
-- Lowest checkout cost from this snapshot, in copper. Stacks indivisible for
-- item listings; commodity listings can be bought in partial quantities.
function M.quote(book, need)
    if not book then return nil end
    if book.unit then return book.unit*need end
    if book.commodity then
        local total = 0
        for _, lot in ipairs(book.lots) do
            local take = math.min(need, lot[1])
            total, need = total + take * lot[2], need - take
            if need == 0 then return total end
        end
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
function M.bagCounts(api, firstBag, lastBag, crates)
    local found, known={},{}
    if not api or not api.GetContainerNumSlots or not api.GetContainerItemInfo then return found end
    for _,crate in ipairs(crates) do known[crate[1]]=true end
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
function M.rank(crates, books, level, sortBy, desc, locale, search, owned)
    locale=locale or 3
    local rows={}
    local q=M.fold(search):match("^%s*(.-)%s*$")
    for _,crate in ipairs(crates) do
        local label=crate[locale]
        local short=crate.delivery and label or label:match(": (.+)$") or label
        local inBags=owned and owned[crate[1]]
        local matches=M.fold(label):find(q,1,true)
        if not matches and crate.questID then
            local item=crate.delivery or crate[5][1]
            matches=M.fold(item[locale]):find(q,1,true) or tostring(crate.questID)==q
                or M.fold(M.turnInText(crate,locale)):find(q,1,true)
        end
        if (not owned or inBags) and crate[2]<=level and matches then
            local box=inBags and 0 or M.quote(books[crate[1]],1)
            local allMat,options=true,{}
            for _,opt in ipairs(crate[5]) do
                local book=books[opt[1]]
                if not book then allMat=false end
                options[#options+1]={opt=opt,price=M.quote(book,opt[2]),checked=book~=nil}
            end
            table.sort(options,function(a,b)
                return orderPrice(a.price,b.price,false,a.opt[1]<b.opt[1])
            end)
            local first=options[1]
            local best,matCost
            if first and first.price then best,matCost=first.opt,first.price end
            rows[#rows+1]={crate=crate,box=box,best=best,mat=matCost,options=options,
                label=short,key=M.fold(short),owned=inBags,total=crate.delivery and box or box and matCost and box+matCost or nil,
                allMat=allMat,all=allMat and (inBags~=nil or books[crate[1]]~=nil)}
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
        local k=sortBy=="fill" and "mat" or "total"
        return orderPrice(a[k],b[k],desc,tie)
    end)
    return rows
end
function M.visible(rows, expanded, sortBy)
    local result={}
    for _,row in ipairs(rows) do
        result[#result+1]={row=row}
        if sortBy=="name" and expanded[row.crate[1]] then
            for _,option in ipairs(row.options) do
                result[#result+1]={row=row,option=option}
            end
        end
    end
    return result
end
