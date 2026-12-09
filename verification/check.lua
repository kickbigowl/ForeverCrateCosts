-- Run from the extracted verification ZIP: lua check.lua (or texlua check.lua).
local M={}
for _,file in ipairs({"Data","Quests","Locations","Pricing","History"}) do
    assert(loadfile("ForeverCrateCosts/"..file..".lua"))("ForeverCrateCosts",M)
end
local function readTSV(name,fn)
    local f=assert(io.open(name))
    local function split(line)
        local fields={}
        for value in (line:gsub("\r$","").."\t"):gmatch("(.-)\t") do fields[#fields+1]=value end
        return fields
    end
    local header=split(assert(f:read("*l")))
    for line in f:lines() do
        local fields=split(line)
        assert(#fields==#header,name.." has a malformed row")
        local row={}
        for i,k in ipairs(header) do row[k]=fields[i] end
        fn(row)
    end
    f:close()
end

local function closeEnough(a,b)
    return a==b or (a and b and math.abs(a-b)<0.000001)
end
local function checkStats(row,mean,n,current)
    assert(n==tonumber(row.samples) and closeEnough(mean,tonumber(row.mean_copper)), "wrong history mean/count")
    local percent=mean and current and 100*(current-mean)/mean or nil
    assert(closeEnough(percent,tonumber(row.change_percent)), "wrong price change")
end
local limit=M.historyLimit
local visits={}
for i=1,limit+1 do visits[i]={} end
local function price(row,i)
    return tonumber(row[i==limit+1 and "current" or ("visit_"..i)])
end

local required,entries={},{}
local function need(id,q)
    required[id]=required[id] or {}
    required[id][q]=true
end
for _,group in ipairs({M.crates,M.quests}) do
    for _,entry in ipairs(group) do
        assert(not entries[entry[1]])
        entries[entry[1]]=entry
        need(entry[1],1)
        if entry.delivery then need(entry.delivery[1],entry.delivery[2]) end
        for _,option in ipairs(entry[5]) do need(option[1],option[2]) end
    end
end
local hist={}
local checked=0
readTSV("prices.tsv",function(row)
    local id,q=tonumber(row.item_id),tonumber(row.quantity)
    local scannable=not (entries[id] and entries[id].bound)
    assert(required[id] and required[id][q],"duplicate or unknown item and quantity")
    required[id][q]=nil
    for i,items in ipairs(visits) do
        items[id]=items[id] or {}
        local value=price(row,i)
        items[id][q]=value or false
        if scannable then
            local lots=value and {{q,value}} or {}
            local book=M.compactBook(id,{commodity=false,lots=lots})
            assert(book.lots==nil and M.quote(book,q)==value,"wrong compacted checkout for "..id)
        end
    end
    checked=checked+1
end)
for _,remaining in pairs(required) do assert(not next(remaining),"missing fixture price row") end
for i=1,limit do M.closeVisit(hist,visits[i],i) end
assert(#hist==limit)
readTSV("prices.tsv",function(r)
    local mean,n=M.historyMean(hist,M.historyItemCost,tonumber(r.item_id),tonumber(r.quantity))
    checkStats(r,mean,n,price(r,limit+1))
end)

local ranking={}
for i,items in ipairs(visits) do
    local books,bags={},{}
    for id,quotes in pairs(items) do books[id]={quotes=quotes} end
    for id in pairs(entries) do bags[id]=1 end
    ranking[i]={[0]={},[1]={}}
    for owned=0,1 do
        for _,group in ipairs({M.crates,M.quests}) do
            local rows=M.rank(group,books,100,"total",false,4,"",owned==1 and bags or nil)
            for _,r in ipairs(rows) do ranking[i][owned][r.crate[1]]=r end
        end
    end
end
local covered={}
local totalCount=0
readTSV("totals.tsv",function(row)
    local id,owned=tonumber(row.entry_id),tonumber(row.owned)
    local entry=assert(entries[id])
    assert(owned==0 or owned==1)
    covered[id]=covered[id] or {}
    assert(not covered[id][owned],"duplicate entry/mode")
    covered[id][owned]=true
    for i,items in ipairs(visits) do
        local expected=price(row,i)
        assert(M.historyRowCost(items,entry,owned==1)==expected, "wrong historical total for "..id)
        local shown=assert(ranking[i][owned][id])
        local display=expected
        if entry.bound and owned==1 then display=0 end
        assert(shown.total==display,"wrong current total for "..id)
    end
    local mean,n=M.historyMean(hist,M.historyRowCost,entry,owned==1)
    checkStats(row,mean,n,price(row,limit+1))
    totalCount=totalCount+1
end)
for id in pairs(entries) do assert(covered[id] and covered[id][0] and covered[id][1]) end
M.closeVisit(hist,visits[limit+1],limit+1)
assert(#hist==limit and hist[1].time==2 and hist[limit].time==limit+1)
print(("PASS: %d item/quantity pairs, %d entry/mode comparisons, %d visits + current"):format(checked,totalCount,limit))
