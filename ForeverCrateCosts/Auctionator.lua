local _, M = ...
local adapter={reads=0,updates=0,errors=0}
M.auctionator=adapter
local function api() return Auctionator and Auctionator.API and Auctionator.API.v1 end
function adapter.available() local a=api(); return a and type(a.GetAuctionPriceByItemID)=="function" end
function adapter.price(id)
    local a=api()
    if not a or type(a.GetAuctionPriceByItemID)~="function" then return end
    local ok,v=pcall(a.GetAuctionPriceByItemID,"ForeverCrateCosts",id)
    adapter.reads=adapter.reads+1
    if not ok then adapter.errors=adapter.errors+1; return end
    if type(v)~="number" or v<=0 or v>=math.huge then return end
    local age
    if type(a.GetAuctionAgeByItemID)=="function" then
        local success,value=pcall(a.GetAuctionAgeByItemID,"ForeverCrateCosts",id)
        if success and type(value)=="number" then age=value end
    end
    return {unit=math.max(1,math.ceil(v)),age=age,state=age==0 and "current" or age and "stale" or "undated",source="auctionator"}
end
local seen=setmetatable({},{__mode="k"})
function adapter.capture(payload, token, key, now, after, complete)
    if type(payload)~="table" or seen[payload] or not token or not key then return end
    seen[payload]=true
    local id="auctionator/"..token
    for _,r in ipairs(M.storage().markets[key] or {}) do if r.id==id then return end end
    local prices, cursor={},1
    local function step()
        local limit=math.min(cursor+255,#payload)
        for i=cursor,limit do
            local info=payload[i].replicateInfo
            if info then
                local item,qty,total=info[17],info[3],info[10]
                if M.quantities[item] and type(total)=="number" and total>0 and type(qty)=="number" and qty>0 then
                    local price=math.max(1,math.ceil(total/qty))
                    if not prices[item] or price<prices[item] then prices[item]=price end
                end
            end
        end
        cursor=limit+1
        if cursor<=#payload then after(0,step); return end
        local items={}
        for item,unit in pairs(prices) do
            local quotes={[1]=unit}
            for q in pairs(M.quantities[item]) do quotes[q]=q*unit end
            items[item]=quotes
        end
        if M.recordScan(key,id,"auctionator",items,now) and complete then complete() end
    end
    after(0,step)
end
function adapter.attach(onUpdate)
    local a=api()
    if not a then return end
    if not adapter.public and type(a.RegisterForDBUpdate)=="function" then
        adapter.public=pcall(a.RegisterForDBUpdate,"ForeverCrateCosts",function()
            adapter.updates=adapter.updates+1
            onUpdate()
        end)
    end
    local full=Auctionator.FullScan
    local event=full and full.Events and full.Events.ScanComplete
    local bus=Auctionator.EventBus
    if not adapter.listener and event and bus and type(bus.Register)=="function" then
        local listener={}
        function listener:ReceiveEvent(name,payload)
            if name~=event then return end
            local token=Auctionator.SavedState and Auctionator.SavedState.TimeOfLastReplicateScan
            if token then adapter.capture(payload,token,M.marketKey(),GetServerTime(),C_Timer.After,onUpdate) end
        end
        if pcall(bus.Register,bus,listener,{event}) then adapter.listener=listener end
    end
end
