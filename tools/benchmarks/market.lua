local M={}
for _,file in ipairs({"Data","Quests","Locations","Pricing","History","Snapshots","Auctionator"}) do
    assert(loadfile("ForeverCrateCosts/"..file..".lua"))("ForeverCrateCosts",M)
end
local function median(t) table.sort(t);return t[math.ceil(#t/2)] end
for _,size in ipairs({1000,10000,50000}) do
    local lots,db={},{}
    for i=1,size do
        local id=i%13==0 and 2447 or 1000000+i
        lots[i]={replicateInfo={[17]=id,[3]=4,[10]=i+100}}
        db[id]=i+100
    end
    Auctionator={API={v1={GetAuctionPriceByItemID=function(_,id) return db[id] end}}}
    local total,slices,lookup,peak={}, {}, {}, 0
    for run=1,25 do
        -- A fresh payload identity represents a new completed scan.
        local payload=lots
        local pending
        local function schedule(_,fn) pending=fn end
        local start=os.clock()
        M.auctionator.capture(payload,run,"bench-"..size,run,schedule)
        while pending do
            local f=pending;pending=nil
            local tick=os.clock()
            f()
            local elapsed=(os.clock()-tick)*1000
            slices[#slices+1]=elapsed
            peak=math.max(peak,elapsed)
        end
        total[#total+1]=(os.clock()-start)*1000
        -- Copy the outer list outside the timed interval, as Auctionator does on each scan.
        local fresh={}
        for i,v in ipairs(lots) do fresh[i]=v end
        lots=fresh
        start=os.clock()
        for id in pairs(M.quantities) do M.auctionator.price(id) end
        lookup[#lookup+1]=(os.clock()-start)*1000
    end
    local list=M.storage().markets["bench-"..size]
    assert(#list==10)
    print(string.format("BENCH: rows=%d runs=25 capture_median_ms=%.3f slice_median_ms=%.3f slice_max_ms=%.3f cache_median_ms=%.3f retained=%d",size,median(total),median(slices),peak,median(lookup),#list))
end
