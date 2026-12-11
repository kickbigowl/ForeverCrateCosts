-- Run from the repository root with Lua 5.1+ or texlua:
-- lua tests/auction.lua /path/to/forever/wow-ui-source [addon/Libs]
-- Pass Libs containing LibStub and LibAHTab to exercise that integration too.
local ui, libs = assert(arg[1], "supply the Forever UI source path"), arg[2]
local function read(path)
    local f = assert(io.open(path))
    local value = f:read("*a")
    f:close()
    return value
end
unpack = unpack or table.unpack
strmatch = string.match
local compile = loadstring or load
local function noop() end
local objects, widget = {}, {}
local function make(kind, parent)
    local o = setmetatable({kind=kind, parent=parent, shown=true, scripts={}, points={}}, {__index=widget})
    objects[#objects+1] = o
    return o
end
function widget:SetScript(k, f) self.scripts[k]=f end
function widget:HookScript(k, f)
    local previous=self.scripts[k]
    self:SetScript(k,function(...) if previous then previous(...) end; f(...) end)
end
function widget:run(k, ...) if self.scripts[k] then self.scripts[k](self, ...) end end
function widget:IsShown() return self.shown end
function widget:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function widget:SetShown(v)
    v=not not v
    if self.shown~=v then self.shown=v; self:run(v and "OnShow" or "OnHide") end
end
function widget:Show() self:SetShown(true) end
function widget:Hide() self:SetShown(false) end
function widget:IsObjectType(k) return self.kind==k end
function widget:SetPoint(point, ...) self.points[point]={...} end
function widget:ClearAllPoints() self.points={} end
function widget:GetNumPoints() return next(self.points) and 1 or 0 end
function widget:CreateTexture() return make("Texture",self) end
function widget:CreateFontString(_, _, font)
    local f=make("FontString",self)
    f.font=font
    return f
end
function widget:SetFontString(f) self.fontString=f end
function widget:SetText(s)
    if self.text==s then return end
    self.text=s
    if self.fontString then self.fontString:SetText(s) end
    if self.kind=="EditBox" then self:run("OnTextChanged") end
end
function widget:GetText() return self.text end
function widget:SetChecked(value) self.checked=value end
function widget:SetEnabled(v) self.disabled=not v end
function widget:Click() if not self.disabled then self:run("OnClick") end end
function widget:SetTitle(s) self.title=s end
function widget:GetHeight() return self.height or 328 end
function widget:SetTexture(v) self.texture=v end
function widget:GetFrameLevel() return 5 end
function widget:SetHeight(h) self.height=h end
function widget:SetWidth(w) self.width=w end
function widget:SetSize(w,h) self.width,self.height=w,h end
function widget:SetVerticalScroll(y) self.offset=y; self:run("OnVerticalScroll",y) end
function widget:GetVerticalScroll() return self.offset or 0 end
function widget:GetVerticalScrollRange() return 10000 end
function widget:SetMaxLines(n) self.maxLines=n end
for _,k in ipairs({"SetFrameLevel","EnableMouse","SetWordWrap","SetJustifyH","SetColorTexture","SetTextColor","SetHighlightTexture",
    "SetAllPoints","SetScrollChild","SetAutoFocus","SetMaxLetters","SetID","RegisterEvent","ClearFocus",
    "UpdateScrollChildRect","SetHitRectInsets"}) do widget[k]=noop end
function CreateFrame(kind,id,parent,template)
    local o=make(kind,parent)
    if id then _G[id]=o end
    if template=="AuctionHouseFrameDisplayModeTabTemplate" then
        parent.Tabs=parent.Tabs or {}
        table.insert(parent.Tabs,o)
        o:SetScript("OnClick",function(self) self.parent:SetDisplayMode(self.displayMode) end)
    end
    return o
end
function hooksecurefunc(obj,k,f)
    local old=obj[k]
    obj[k]=function(...) old(...); f(...) end
end
function PanelTemplates_SelectTab(tab) tab.selected=true end
function PanelTemplates_DeselectTab(tab) tab.selected=false end
function PanelTemplates_UpdateTabs(parent)
    for i,tab in ipairs(parent.Tabs) do tab.selected=(parent.selectedTab==i) end
end
function PanelTemplates_SetTab(parent,n) parent.selectedTab=n; PanelTemplates_UpdateTabs(parent) end
function PanelTemplates_SetNumTabs(parent,n)
    for i=2,n do parent.Tabs[i]:SetPoint("TOPLEFT",parent.Tabs[i-1],"TOPRIGHT",3,0) end
end
PanelTemplates_TabResize,StaticPopup_Hide=noop,noop
AuctionHouseFrameMixin={}
local shared=ui.."/Interface/AddOns/Blizzard_AuctionHouseUI/Shared/"
local source=read(shared.."Blizzard_AuctionHouseFrame.lua")
local a=assert(source:find("AuctionHouseFrameDisplayMode = {",1,true))
local b=assert(source:find("function AuctionHouseFrameMixin:IsListingAuctions()",a,true))
assert(compile(source:sub(a,b-1)))()
local root=CreateFrame("Frame","AuctionHouseFrame")
root.SetDisplayMode,root.GetDisplayMode=AuctionHouseFrameMixin.SetDisplayMode,AuctionHouseFrameMixin.GetDisplayMode
function root:GetCategoriesList() return {IsWoWTokenCategorySelected=function() return false end} end
function root:UpdateTitle() self:SetTitle("Auction House") end
for _,mode in pairs(AuctionHouseFrameDisplayMode) do
    for _,key in ipairs(mode) do root[key]=root[key] or make("Frame",root); root[key].GetItem=noop end
end
for _,k in ipairs(AuctionHouseFrameDialogs) do root[k]=make("Frame",root) end
root.MoneyFrameBorder=make("Frame",root)
root.tabsForDisplayMode={}
for i,k in ipairs({"Buy","ItemSell","Auctions"}) do
    local tab=CreateFrame("Button",nil,root,"AuctionHouseFrameDisplayModeTabTemplate")
    tab.displayMode=AuctionHouseFrameDisplayMode[k]
    root.tabsForDisplayMode[tab.displayMode]=i
end
root:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
local lib, otherTab, other
if libs then
    dofile(arg[3] or libs.."/LibStub/LibStub.lua")
    dofile(libs.."/LibAHTab/LibAHTab.lua")
    lib=LibStub("LibAHTab-1-0")
    other=make("Frame",root)
    lib:CreateTab("other",other,"Auctionator","Auctionator")
    otherTab=lib:GetButton("other")
end
local now, timer=0,nil
local zone=1454
GetRealmID=function() return 42 end
GetCurrentRegionName=function() return "EU" end
UnitLevel=function(unit) assert(unit=="player"); return 19 end
UnitFactionGroup=function() return "Horde" end
C_Map={GetBestMapForUnit=function() return zone end}
GetServerTime=function() return 100000+math.floor(now) end
GetLocale=function() return "ruRU" end
GetTime=function() return now end
date=function() return "08:40" end
GameTooltip=make("Tooltip")
GameTooltip.SetOwner=noop
GameTooltip.AddDoubleLine=noop
GameTooltip.AddLine=function(self,line) self.lines[#self.lines+1]=line end
GameTooltip.lines={}
SlashCmdList={}
Enum={AuctionHouseSortOrder={Price=0,Buyout=4}}
C_CurrencyInfo={GetCoinTextureString=function(n) return tostring(n).."c" end}
C_Timer={After=function(_,f) f() end, NewTicker=function(_,f)
    assert(not timer or timer.cancelled,"more than one active ticker")
    timer={run=f,Cancel=function(self) self.cancelled=true end}
    return timer
end}
local function step(dt) now=now+(dt or 1); assert(not timer.cancelled); timer.run() end
local requests, pages={},{}
local lots, complete, equipment={}, {}, {[5540]=true}
local ready=true
local keysReady=false
local cacheLoads=0
local hasResults=true
C_Item={GetItemIconByID=function(id) return 100000+id end,
    RequestLoadItemDataByID=function(id) assert(id==8069); cacheLoads=cacheLoads+1 end}
local function sender(name)
    return function(k,sorts,separate)
        assert(keysReady and separate and sorts[1].sortOrder==(k.itemID==8069 and 0 or 4) and not sorts[1].reverseSort)
        requests[#requests+1]={id=k.itemID,name=name}
    end
end
local function id(k) return type(k)=="table" and k.itemID or k end
local function more(k) pages[#pages+1]=id(k); return false end
C_AuctionHouse={
    MakeItemKey=function(i) return {itemID=i,itemLevel=0,itemSuffix=0,battlePetSpeciesID=0} end,
    GetItemKeyInfo=function(k)
        if keysReady then return {isEquipment=equipment[k.itemID],isCommodity=k.itemID==8069} end
    end,
    HasSearchResults=function() return hasResults end,
    SendSearchQuery=sender("search"), SendSellSearchQuery=sender("sell"),
    IsThrottledMessageSystemReady=function() return ready end,
    RequestMoreCommoditySearchResults=more, RequestMoreItemSearchResults=more,
}
for _,k in ipairs({"Item","Commodity"}) do
    C_AuctionHouse["HasFull"..k.."SearchResults"]=function(key) return complete[id(key)] end
    C_AuctionHouse["GetNum"..k.."SearchResults"]=function(key) return #lots[id(key)] end
    C_AuctionHouse["Get"..k.."SearchResultInfo"]=function(key,i) return lots[id(key)][i] end
end
C_QuestLog={IsQuestFlaggedCompleted=function() return false end}
local M={}
for file in read("ForeverCrateCosts/ForeverCrateCosts.toc"):gmatch("[^\n\r]+") do
    if file:match("%.lua$") then assert(loadfile("ForeverCrateCosts/"..file))("ForeverCrateCosts",M) end
end
local function find(pred)
    for _,o in ipairs(objects) do if pred(o) then return o end end
end
local function button(text) return assert(find(function(o) return o.kind=="Button" and o.text==text end),text) end
local frame=assert(find(function(o) return o.scripts.OnEvent end))
local function event(ev,k) frame:run("OnEvent",ev,k) end
event("AUCTION_HOUSE_SHOW")
local tab=lib and lib:GetButton("ForeverCrateCosts") or ForeverCrateCostsTab
assert(timer==nil and not find(function(o) return o.kind=="EditBox" end),"page must initialize on demand")
tab:Click()
local pane=lib and tab.frameRef or root.ForeverCrateCostsPage
assert(tab.selected and pane:IsVisible() and not root.BrowseResultsFrame:IsVisible() and root.MoneyFrameBorder:IsVisible())
assert(root.title=="Ящики" and pane.points.TOPLEFT[1]==root.AuctionsFrame)
local search=assert(find(function(o) return o.kind=="EditBox" end))
local function row()
    return assert(find(function(o) return o.result and o:IsVisible() end))
end
button("Задания"):Click()
search:SetText("94256")
assert(row().l.text=="20")
button("Все уровни"):Click()
assert(not find(function(o) return o.result and o:IsVisible() end))
event("PLAYER_LEVEL_UP",20)
assert(row().result.crate.questID==94256)
button("Мой уровень"):Click()
search:SetText("94237")
assert(row().result.crate.questID==94237 and row().a.font=="GameFontHighlight" and row().itemIcon.texture==364037 and row().goodsIcon.texture==108069)
local scan=button("Обновить цены")
scan:Click(); step(); step()
assert(#requests==0 and cacheLoads==1 and not timer.cancelled,"cold key must load before sending")
keysReady=true; step()
assert(requests[1].id==8069 and requests[1].name=="search")
tab:Click()
assert(not timer.cancelled)
event("COMMODITY_SEARCH_RESULTS_UPDATED",1); step()
assert(#requests==1 and #pages==0)
event("COMMODITY_SEARCH_RESULTS_UPDATED",8069); step()
assert(#pages==1 and pages[1]==8069 and row().result.mat==nil)
lots[8069]={
    {quantity=150,unitPrice=12}, {quantity=100,unitPrice=10,numOwnerItems=10,containsOwnerItem=true},
    {quantity=1000,unitPrice=1,containsAccountItem=true,totalNumberOfOwners=1}, {quantity=20,unitPrice=1,itemID=1},
}
complete[8069]=true
event("COMMODITY_SEARCH_RESULTS_ADDED",8069); step()
assert(row().result.mat==2220 and row().result.total==nil)
step()
local writ=264037
assert(requests[2].id==writ)
event("ITEM_SEARCH_RESULTS_UPDATED",{itemID=writ,itemSuffix=1}); step()
assert(#pages==1)
event("ITEM_SEARCH_RESULTS_UPDATED",{itemID=writ}); step()
assert(#pages==2 and pages[2]==writ)
lots[writ]={{auctionID=12,quantity=1,buyoutAmount=530},{auctionID=13,quantity=1,bidAmount=1},
    {auctionID=14,quantity=1,buyoutAmount=1,containsOwnerItem=true}}
complete[writ]=true
event("ITEM_SEARCH_RESULTS_ADDED",{itemID=writ}); step()
assert(timer.cancelled and row().result.total==2750 and row().e:GetText()=="2750c")
search:SetText("94220")
scan:Click(); step()
assert(requests[#requests].id==5540 and requests[#requests].name=="sell")
local key={itemID=5540}
lots[5540]={{auctionID=2,itemKey={itemID=5540,itemSuffix=97},quantity=1,buyoutAmount=501},
    {auctionID=2,quantity=1,buyoutAmount=501},{auctionID=12,itemKey={itemID=9},quantity=1,buyoutAmount=1}}
complete[5540]=true
event("ITEM_SEARCH_RESULTS_UPDATED",key); step()
assert(row().result.mat==501)
step(); step(13); step(); step(13)
assert(timer.cancelled and not row().result.total)
search:SetText("94237"); assert(row().result.total==2750,"filtered scans must preserve unrelated quotes")
scan:Click(); step(); step(13); step(); step(13); step()
assert(requests[#requests].id==writ and not row().result.mat,"a timed-out item must not block the next item")
if lib then
    otherTab:Click()
    assert(other:IsVisible() and not pane:IsVisible() and timer.cancelled)
    tab:Click()
    assert(not other:IsVisible() and pane:IsVisible())
else
    root.Tabs[3]:Click()
    assert(root.AuctionsFrame:IsVisible() and not pane:IsVisible() and timer.cancelled)
    tab:Click()
end
scan:Click(); step(); SlashCmdList.FOREVERCRATECOSTS()
assert(timer.cancelled and root.BrowseResultsFrame:IsVisible() and not pane:IsVisible())
event("ITEM_SEARCH_RESULTS_UPDATED",{itemID=writ})
event("AUCTION_HOUSE_CLOSED"); event("AUCTION_HOUSE_SHOW"); tab:Click()
assert(row().result.total==nil)
search:SetText("киккль"); assert(row().result.crate.questID)
search:SetText("94237"); ready=false; scan:Click(); step(46); assert(timer.cancelled)
local past=assert(ForeverCrateCostsDB.markets["EU/42/Horde/1454"])
assert(#past==1 and past[1].items[8069][200]==2220 and past[1].items[writ][1]==530)
assert(row().history.text:find("2750c",1,true))
local function reopen()
    root.Tabs[1]:Click()
    event("AUCTION_HOUSE_CLOSED")
    event("AUCTION_HOUSE_SHOW")
    tab:Click()
end
local function scanOrder(unit, qty)
    lots[8069]={{quantity=qty or 200,unitPrice=unit}}
    scan:Click(); step()
    event("COMMODITY_SEARCH_RESULTS_UPDATED",8069); step(); step()
    event("ITEM_SEARCH_RESULTS_UPDATED",{itemID=writ}); step()
    assert(timer.cancelled)
end
ready=true
scanOrder(12)
assert(row().history.text:find("+3,2%",1,true),"compare to the previous visit, excluding current")
scanOrder(13)
assert(#past==3 and row().history.text:find("+6,6%",1,true),"each completed scan has its own comparable value")
row():run("OnEnter")
assert(table.concat(GameTooltip.lines," "):find("2407c",1,true),"per-material history tooltip")
reopen()
assert(#past==3 and past[3].items[8069][200]==2600)
reopen(); assert(#past==3,"no scan, no history slot")
scanOrder(1,199); reopen()
assert(#past==4 and past[4].items[8069][200]==false)
assert(row().history.text:find("3/10",1,true),"insufficient stock must not count as zero")
zone=1434; reopen()
assert(row().history.text=="","another auction zone has its own history")
Auctionator={API={v1={GetAuctionPriceByItemID=function() return 750 end}}}
reopen()
assert(row().result.mat==150000)
reopen()
assert(ForeverCrateCostsDB.markets["EU/42/Horde/1434"]==nil,"cached estimates must not enter history")
scanOrder(20)
event("PLAYER_LOGOUT"); event("AUCTION_HOUSE_CLOSED")
assert(#ForeverCrateCostsDB.markets["EU/42/Horde/1434"]==1,"logout commits the visit only once")
-- Filtering by bags still needs a current writ quote to calculate full value.
C_Container={
    GetContainerNumSlots=function(bag) return bag==0 and 2 or 0 end,
    GetContainerItemInfo=function(_,slot)
        if slot==1 then return {itemID=writ,stackCount=1} end
        return {itemID=8069,stackCount=50}
    end,
}
reopen()
button("В сумках"):Click()
scanOrder(20)
assert(requests[#requests].id==writ and row().result.haveBox==1)
assert(row().result.market==4530 and row().result.shortfall==3000)
assert(row().e:GetText()=="4530c" and row().c:GetText()=="3000c")
-- An update can precede usable search results. Retry the same item before paging.
hasResults=false
scan:Click(); step()
local sent=#requests
event("COMMODITY_SEARCH_RESULTS_UPDATED",8069); step()
assert(#requests==sent+1 and requests[#requests].id==8069)
hasResults=true
event("COMMODITY_SEARCH_RESULTS_UPDATED",8069); step(); step()
event("ITEM_SEARCH_RESULTS_UPDATED",{itemID=writ}); step()
assert(timer.cancelled and row().result.market==4530)
-- A missing key times out without sending bogus auction queries or writing history.
local originalKeyInfo=C_AuctionHouse.GetItemKeyInfo
C_AuctionHouse.GetItemKeyInfo=function(k)
    if k.itemID~=8069 then return originalKeyInfo(k) end
end
local beforeMiss=#requests
scan:Click(); step(); step(16); step()
assert(#requests==beforeMiss+1 and requests[#requests].id==writ)
event("ITEM_SEARCH_RESULTS_UPDATED",{itemID=writ}); step()
assert(timer.cancelled and row().result.market==nil)
C_AuctionHouse.GetItemKeyInfo=originalKeyInfo
local beforeRetry=#requests
button("Повторить: 1"):Click(); step()
assert(#requests==beforeRetry+1 and requests[#requests].id==8069)
event("COMMODITY_SEARCH_RESULTS_UPDATED",8069); step()
assert(timer.cancelled and row().result.market==4530)
button("За 100 реп."):Click()
assert(row().result.repCost==4530*100/row().result.crate.rep)
row().select:Click()
assert(ForeverCrateCostsShopping[writ].count==1)
button("Список покупок"):Click()
local planned=find(function(o) return o.entry and o.entry.id==writ and o:IsVisible() end)
assert(planned and planned.entry.count==1)
assert(not planned.plus:IsShown() and ForeverCrateCostsShopping[writ].count==1)
local function material() return find(function(o) return o.item and o.item.id==8069 and o:IsVisible() end) end
assert(material().item.missing==150)
lots[8069]={{quantity=400,unitPrice=20}}
scan:Click()
step(); assert(requests[#requests].id==8069)
event("COMMODITY_SEARCH_RESULTS_UPDATED",8069); step()
assert(timer.cancelled)
assert(material().item.cost==3000,"one-time writ needs only one bundle")
local searched
function root:SetSearchText(value) searched=value; return true end
root.SearchBar.StartSearch=function() assert(searched==M.itemLabels[8069][4]) end
material():Click()
assert(root:GetDisplayMode()==AuctionHouseFrameDisplayMode.Buy)
tab:Click()
button("Закрыть список"):Click()
button("Можно сдать"):Click()
assert(not find(function(o) return o.result and o:IsVisible() end))
button("[Можно сдать]"):Click()
assert(row().result.crate[1]==writ)
C_QuestLog.IsQuestFlaggedCompleted=function() return nil end
event("QUEST_LOG_UPDATE")
assert(row().place.text:find("Статус неизвестен",1,true) and row().select.disabled)
button("Список покупок"):Click()
assert(not material() and ForeverCrateCostsShopping[writ], "unknown status suspends purchases")
C_QuestLog.IsQuestFlaggedCompleted=function() return false end
event("QUEST_LOG_UPDATE")
assert(material() and material().item.missing==150)
event("QUEST_TURNED_IN",94237)
assert(not material() and not ForeverCrateCostsShopping[writ])
button("Закрыть список"):Click()
assert(row().place.text:find("Сдано",1,true) and row().select.disabled)
row().select:Click()
assert(not ForeverCrateCostsShopping[writ])
-- Seven snapshots in the existing SavedVariables format, written by 1.5.0.
local history={}
for i,p in ipairs({53,51,55,40,57,48,56}) do
    history[i]={time=i,items={[2447]={[20]=p*20}}}
end
local oldest=history[1]
for i,p in ipairs({49,60,42}) do M.closeVisit(history,{[2447]={[20]=p*20}},7+i) end
assert(#history==10 and history[1]==oldest and history[10].time==10)
local mean,n=M.historyMean(history,M.historyItemCost,2447,20)
assert(n==10 and mean==1022)
assert(math.abs(100*(800-mean)/mean+21.722113503)<0.00001)
M.closeVisit(history,{},11)
assert(history[1]==oldest and #history==10)
M.closeVisit(history,{[2447]={[20]=800}},11)
assert(#history==10 and history[1].time==2 and history[10].time==11)
local crate={500,1,"test","test",{{100,2,"A","A"},{101,3,"B","B"}}}
local prices={[500]={[1]=30},[100]={[2]=80}}
assert(M.historyRowCost(prices,crate)==nil)
prices[101]={[3]=false}
assert(M.historyRowCost(prices,crate)==110 and M.historyRowCost(prices,crate,1)==80)
prices[101][3]=75
assert(M.historyRowCost(prices,crate)==105 and M.historyRowCost(prices,crate,nil,crate[5][1])==110)
local compact=M.compactBook(2447,{commodity=true,lots={{20,40}}})
assert(not compact.lots and M.quote(compact,20)==800 and not M.quote(compact,2000))
local book={commodity=false,lots={{3,13},{3,14},{5,33}}}
assert(M.quote(book,5)==27 and M.quote(book,1)==13 and M.quote(book,12)==nil)
assert(book.quotes[5]==27 and book.quotes[12]==false)
-- Compare the stack solver with an exhaustive checkout for many small baskets.
for seed=1,40 do
    local bs={commodity=false,lots={}}
    for j=1,6 do bs.lots[j]={1+(seed*j)%7,1+(seed+j*j)%17} end
    for need=1,24 do
        local best
        for mask=0,63 do
            local q,c=0,0
            for j,lot in ipairs(bs.lots) do
                if math.floor(mask/2^(j-1))%2==1 then q=q+lot[1]; c=c+lot[2] end
            end
            if q>=need and (not best or c<best) then best=c end
        end
        assert(M.quote(bs,need)==best)
    end
end
print("PASS: "..(lib and "LibAHTab" or "Blizzard native tabs")..", scanner lifecycle, both pagers, scan history, 200-shot order, 960 basket checks")

-- Count work through actual mocked events when the tab is closed.
root.Tabs[1]:Click()
local before=M.auctionator.reads
local initialObjects=#objects
local start=os.clock()
for i=1,1000 do event("BAG_UPDATE_DELAYED") end
assert(M.auctionator.reads==before and #objects==initialObjects)
print(string.format("BENCH: closed_bag_events=1000 ms=%.3f price_reads=0 new_widgets=0",(os.clock()-start)*1000))
