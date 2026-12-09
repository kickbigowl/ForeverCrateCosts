local _, M = ...
M.tracked={}
for _,group in ipairs({M.crates,M.quests}) do
    for _,entry in ipairs(group) do M.tracked[entry[1]]=true; for _,opt in ipairs(entry[5]) do M.tracked[opt[1]]=true end end
end
local db
local function number(v) return type(v)=="number" and v>=0 and v<math.huge end
local function valid(record)
    if type(record)~="table" or type(record.id)~="string" or not number(record.time)
       or type(record.items)~="table" or (record.source~="auctionator" and record.source~="targeted") then return false end
    for id,quotes in pairs(record.items) do
        if not M.quantities[id] or type(quotes)~="table" then return false end
        for qty,value in pairs(quotes) do
            if not number(qty) or qty<1 or (value~=false and not number(value)) then return false end
        end
    end
    return true
end
function M.storage()
    if db then return db end
    local old=ForeverCrateCostsDB
    if type(old)=="table" and old.version~=nil and old.version~=2 then
        M.storageWarning="Unknown save version; using session history"
        old={}
    else
        old=type(old)=="table" and old or {}
        ForeverCrateCostsDB=old
    end
    db=old
    db.version=2
    db.settings=type(db.settings)=="table" and db.settings or {}
    db.markets=type(db.markets)=="table" and db.markets or {}
    db.sequence=number(db.sequence) and math.floor(db.sequence) or 0
    for key,records in pairs(db.markets) do
        local clean,seen={},{}
        if type(records)=="table" then
            for i=math.max(1,#records-M.historyLimit+1),#records do
                local r=records[i]
                if valid(r) and not seen[r.id] then clean[#clean+1]=r; seen[r.id]=true end
            end
        end
        db.markets[key]=clean
    end
    if type(ForeverCrateCostsHistory)=="table" and not db.legacyFormat then db.legacyFormat="visits-v1" end
    return db
end
function M.marketKey()
    local realm=GetRealmID and GetRealmID()
    local faction=UnitFactionGroup and UnitFactionGroup("player")
    local zone=C_Map and C_Map.GetBestMapForUnit("player")
    local region=GetCurrentRegionName and GetCurrentRegionName()
    if region and realm and realm>0 and faction and zone then return table.concat({region,realm,faction,zone},"/") end
end
function M.recordScan(key,id,source,items,stamp)
    if not key then return end
    local store=M.storage()
    local list=store.markets[key] or {}
    for _,r in ipairs(list) do if r.id==id then return end end
    local record={id=id,time=stamp,source=source,fresh=true,items=items}
    if not valid(record) then return end
    if #list>=M.historyLimit then table.remove(list,1) end
    list[#list+1]=record
    store.markets[key]=list
    return record
end
function M.scanStats(records,source,reader,...)
    local values, sum, last, prev, stamp={},0
    for _,r in ipairs(records or {}) do
        if r.source==source then
            local price=reader(r.items,...)
            if type(price)=="number" and price>0 then
                prev,last,stamp=last,price,r.time
                values[#values+1]=price
                sum=sum+price
            end
        end
    end
    local n=#values
    if n==0 then return {count=0} end
    table.sort(values)
    local mean=sum/n
    return {count=n,last=last,previous=prev,mean=mean,min=values[1],max=values[n],
        median=(values[math.floor((n+1)/2)]+values[math.ceil((n+1)/2)])/2,
        delta=prev and last-prev,percent=100*(last-mean)/mean,time=stamp}
end
