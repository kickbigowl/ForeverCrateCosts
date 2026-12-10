local M={}
for _,file in ipairs({"Data","Quests","Locations","Pricing","Shopping","History","Snapshots","Auctionator"}) do
    assert(loadfile("ForeverCrateCosts/"..file..".lua"))("ForeverCrateCosts",M)
end
local id,box,scope=2447,248682,"test"
local function quote(v) return v and {[1]=v,[20]=20*v} end
local function at(list,src) return M.scanStats(list,src,M.historyItemCost,id,1) end
ForeverCrateCostsHistory={legacy={{time=10,items={}}}}
ForeverCrateCostsDB={version=2,markets={broken={"bad",{time=1,id="x",source="targeted",items=7}}},settings=12}
local storage=M.storage()
assert(storage.legacyFormat=="visits-v1" and #storage.markets.broken==0 and type(storage.settings)=="table")
assert(not M.auctionator.available() and not M.auctionator.price(id))
local callback,listener
Auctionator={API={v1={GetAuctionPriceByItemID=function(_,key) if key==id then return 19.25 end end,
    GetAuctionAgeByItemID=function() return 2 end,
    RegisterForDBUpdate=function(_,f) assert(not callback);callback=f end}},
    EventBus={Register=function(_,obj) assert(not listener);listener=obj end},FullScan={Events={ScanComplete="complete"}}}
local notified=0
local function changed() notified=notified+1 end
M.auctionator.attach(changed); M.auctionator.attach(changed)
callback();callback()
assert(notified==2 and next(storage.markets.broken)==nil and not M.auctionator.price(99))
local p=M.auctionator.price(id)
assert(p.unit==20 and p.state=="stale" and p.age==2)
Auctionator.API.v1.GetAuctionPriceByItemID=function() error("mock failure") end
assert(not M.auctionator.price(id) and M.auctionator.errors==1)
local function lot(item,n,price) return {replicateInfo={[3]=n,[10]=price,[17]=item}} end
local function after(_,f) f() end
local payload={lot(id,10,101),lot(id,20,180),lot(765,8,0),lot(box,1,55),lot(999999,1,2)}
M.auctionator.capture(payload,12,scope,20,after,changed)
M.auctionator.capture(payload,12,scope,21,after,changed)
M.auctionator.capture({lot(id,1,1)},12,scope,24,after,changed)
local list=storage.markets[scope]
assert(#list==1 and list[1].items[id][1]==9 and not list[1].items[765])
local opt=M.crates[1][5][1]
assert(M.historyRowCost(list[1].items,M.crates[1],nil,opt)==235)
assert(not M.historyRowCost(list[1].items,M.crates[1]))
M.auctionator.capture({lot(box,1,20)},13,scope,25,after,changed)
assert(not M.historyRowCost(list[2].items,M.crates[1],nil,opt),"mixed snapshots")
for i=1,12 do M.recordScan(scope,"t/"..i,"targeted",{[id]=quote(i)},i+30) end
assert(#list==10 and list[1].id=="t/3" and list[10].id=="t/12")
local v=at(list,"targeted")
assert(v.last==12 and v.count==10 and v.mean==7.5 and v.median==7.5 and v.min==3 and v.max==12 and v.delta==1 and v.percent==60)
assert(at(list,"auctionator").count==0)
local c=M.crates[1]
local counts=M.bagCounts({GetContainerNumSlots=function(b) return b+1 end,
    GetContainerItemInfo=function(b,s) if b==0 then return {itemID=box,stackCount=2}
        elseif s<=2 then return {itemID=id,stackCount=12} end end},0,2,{c})
assert(counts[id]==48 and counts[box]==2)
local prices={[box]={unit=55},[id]={unit=9},[765]={unit=12}}
local row=M.rank({c},prices,100,"total",false,4,"мироцвет",nil,counts)[1]
assert(row.ready==2 and row.market==235 and row.shortfall==0 and #M.visible({row},{[box]=true},"total")>1)
local successes,remain=M.allocate({{entry=c,option=opt},{entry=c,option=opt},{entry=c,option=opt}},counts)
assert(successes[1] and successes[2] and not successes[3] and remain[id]==8 and counts[id]==48)
local cheapest=M.rank({c},prices,100,"name",false,3,"",nil,{[box]=1,[765]=20})[1]
assert(cheapest.shortfall==0 and cheapest.market==235 and cheapest.options[1].have==0)
local partial=M.compactBook(id,{commodity=false,lots={{8,23},{10,22},{10,20}}})
assert(M.quote(partial,5)==20 and M.quote(partial,20)==42 and M.quote(nil,0)==0)
print("PASS: optional adapter, callback deduplication, partial coverage, source separation, migration, statistics, materials and shared inventory")
assert(M.referencePrice(id,{}).state=="vendor" and M.referencePrice(999999,{}).state=="missing")
assert(M.referencePrice(id,{{source="auctionator",time=10,items={[id]=quote(99)}}}).state=="historical")


local picks=M.restoreShopping({[box]={count=2,option=id},bad=5,[16000]={count=-1}})
local shopping=M.shoppingList(picks,{[box]=2,[id]=25},{[id]={unit=9}},4)
assert(shopping.needs[id].need==40 and shopping.needs[id].missing==15 and shopping.total==135)
assert(M.shoppingList(picks,{[box]=2,[id]=25},{},4).total==nil)
assert(M.shoppingList(picks,{[box]=2,[id]=40},{},4).total==0)
local big=M.compactBook(id,{commodity=false,lots={{20,40},{20,60},{20,80}}},45)
assert(M.quote(big,45)==180 and not big.lots)
local shared=M.restoreShopping({[248710]={count=1,option=10560},[264085]={count=1,option=10560}})
local combined=M.shoppingList(shared,{[248710]=1,[264085]=1,[10560]=10},{[10560]={unit=4}},4)
assert(combined.needs[10560].need==13 and combined.needs[10560].missing==3 and combined.total==12)
