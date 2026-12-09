local _, M = ...
local ru = GetLocale() == "ruRU"
local function T(a,b) return ru and a or b end
local function name(r) return r[ru and 4 or 3] end
local coinString = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetCoinTextureString
local function money(v, compact)
    if v == nil then return "—" end
    v=math.floor(v)
    local g,s,c=math.floor(v/10000),math.floor(v/100)%100,v%100
    if coinString then
        if compact and g>=1000 then return (s+c>0 and "~" or "")..coinString(g*10000,11) end
        return coinString(v,11)
    end
    local function coin(n,kind)
        return n.."|TInterface\\MoneyFrame\\UI-"..kind.."Icon:11:11:0:0|t"
    end
    if compact and g>=1000 then return (s+c>0 and "~" or "")..coin(g,"Gold") end
    if g>0 then return coin(g,"Gold")..coin(s,"Silver")..coin(c,"Copper") end
    if s>0 then return coin(s,"Silver").." "..coin(c,"Copper") end
    return coin(c,"Copper")
end
local AH = C_AuctionHouse
local frame = CreateFrame("Frame")
local pane, content, tab, scan, filter, sourceButton, status, inner, scroll
local widgets, books = {}, {}
local sortBy, descending, query = "total", false, ""
local expanded, headers = {}, {}
local searchBox, bagButton, boxHeader, emptyState
local bagsOnly, bags = false, {}
local catalog=M.crates
local sections, snapshots={},{}
local itemHeader, footer
local function quests() return catalog==M.quests end
local function entryLabel()
    return quests() and T("Бланк","Writ / item") or T("Пустой ящик","Empty crate")
end
local prevSort, prevDesc
local function bagAPI()
    return C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo
end
local function readBags()
    local idx=Enum and Enum.BagIndex
    local first=idx and idx.Backpack or 0
    local last=idx and (idx.ReagentBag or idx.Bag_4) or NUM_BAG_SLOTS or 4
    bags=M.bagCounts(C_Container,first,last,catalog)
end
local job, doneAt, ticker
local cached = {}
local cacheCount,cacheTotal = 0,0
local mode = "live"
local function cacheAPI()
    local a=Auctionator
    return a and a.API and a.API.v1 and a.API.v1.GetAuctionPriceByItemID
end
local function readCache()
    cached,cacheCount,cacheTotal={},0,0
    local getter=cacheAPI()
    if type(getter)~="function" then return end
    local seen={}
    local function add(id)
        if seen[id] then return end
        seen[id]=true
        cacheTotal=cacheTotal+1
        local ok,v=pcall(getter,"ForeverCrateCosts",id)
        if ok and type(v)=="number" and v>0 and v<math.huge then
            cached[id]={unit=v}
            cacheCount=cacheCount+1
        end
    end
    for _,crate in ipairs(catalog) do
        if not crate.bound then add(crate[1]) end
        for _,opt in ipairs(crate[5]) do add(opt[1]) end
    end
end
local function data()
    return mode=="cache" and cached or books
end
local levelOnly = false
local function maxLevel() return levelOnly and not bagsOnly and UnitLevel("player") or 100 end
local function front(p, text, width, x, y, font)
    local s = p:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
    s:SetPoint("TOPLEFT",x,y)
    s:SetWidth(width)
    s:SetJustifyH("LEFT")
    s:SetWordWrap(false)
    s:SetText(text)
    return s
end
local function button(parent, label, width, x, y, fn)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetSize(width,23)
    b:SetPoint("TOPLEFT",x,y)
    b:SetText(label)
    b:SetScript("OnClick",fn)
    return b
end
local function labelOpt(opt)
    return opt and string.format("%s ×%d",name(opt),opt[2]) or "—"
end
local visits, observations = {}, {}
local market
local function openHistory()
    if market then return end
    local realm=GetRealmID()
    local faction=UnitFactionGroup("player")
    local zone=C_Map.GetBestMapForUnit("player")
    local region=GetCurrentRegionName()
    if not region or not realm or realm<=0 or not faction or not zone then return end
    market=table.concat({region,realm,faction,zone},"/")
    ForeverCrateCostsHistory=ForeverCrateCostsHistory or {}
    visits=ForeverCrateCostsHistory[market] or {}
end
local function closeHistory()
    if market and next(observations) then
        M.closeVisit(visits,observations,GetServerTime())
        ForeverCrateCostsHistory[market]=visits
    end
    market,visits,observations=nil,{},{}
end
local function meanText(mean,count,current)
    if not mean then return end
    local label=string.format(T("Сред. %d/%d: ","Avg %d/%d: "),count,M.historyLimit)..money(math.floor(mean+.5),true)
    if current then
        local percent=100*(current-mean)/mean
        local value=string.format("%+.1f%%",percent)
        if ru then value=value:gsub("%.",",") end
        local color=percent<0 and "|cff9ce0a4" or percent>0 and "|cffffaf9e" or "|cffdedbd4"
        label=label.."   "..color..value.."|r"
    end
    return label
end
local function rowHistory(row,option)
    local selection=option and option.opt
    local mean,count=M.historyMean(visits,M.historyRowCost,row.crate,row.owned,selection)
    local liveTotal
    if mode=="live" then
        liveTotal=M.historyRowCost(observations,row.crate,row.owned,selection)
        -- The current display can be incomplete after a refresh or timeout.
        if option then
            if not option.price or not row.box or liveTotal~=row.box+option.price then liveTotal=nil end
        elseif not row.all or liveTotal~=row.total then liveTotal=nil end
    end
    return meanText(mean,count,liveTotal)
end

local function tooltip(w)
    local row = w.result
    if not row then return end
    GameTooltip:SetOwner(w,"ANCHOR_CURSOR")
    GameTooltip:SetText(name(row.crate),1,.82,0,true)
    if row.crate.questID then
        local place=M.turnInText(row.crate,ru and 4 or 3)
        GameTooltip:AddLine(place or T("Место сдачи не подтверждено","Turn-in location unconfirmed"),.68,.77,.71,true)
    end
    if row.owned then
        GameTooltip:AddLine(T("У тебя в сумках: ","In your bags: ")..row.owned,1,1,1)
    else
        GameTooltip:AddLine((entryLabel()..": ")..money(row.box),1,1,1)
    end
    if not row.owned and not row.crate.bound then
        local box=data()[row.crate[1]]
        local mean,count=M.historyMean(visits,M.historyItemCost,row.crate[1],1)
        local comparison=meanText(mean,count,mode=="live" and box and not box.uncertain and row.box)
        if comparison then GameTooltip:AddLine("    "..comparison,.83,.88,.92,true) end
    end
    local currentTotal=row.total
    if w.option then currentTotal=row.box and w.option.price and row.box+w.option.price end
    if currentTotal then GameTooltip:AddLine(T("Итого: ","Total: ")..money(currentTotal),1,1,1) end
    local totalHistory=rowHistory(row,w.option)
    if totalHistory then
        GameTooltip:AddLine(T("Стоимость сдачи · ","Turn-in cost · ")..totalHistory,.83,.88,.92,true)
    end
    local options=w.option and {w.option.opt} or row.crate[5]
    for _,opt in ipairs(options) do
        local book=data()[opt[1]]
        local p=M.quote(book,opt[2])
        local missing=book and book.uncertain and T("часть лотов не учтена","some lots excluded") or mode=="cache" and T("нет сохранённой цены","no cached price") or book and T("не хватает лотов","insufficient stock") or T("не проверено","not checked")
        local stamp=book and book.time and ("  ("..book.time..")") or ""
        GameTooltip:AddDoubleLine(labelOpt(opt),p and money(p)..(book.uncertain and "*" or "")..stamp or missing,1,1,1,.8,.9,.85)
        local mean,count=M.historyMean(visits,M.historyItemCost,opt[1],opt[2])
        local current=mode=="live" and book and not book.uncertain and p
        local history=meanText(mean,count,current)
        if history then GameTooltip:AddLine("    "..history,.83,.88,.92,true) end
    end
    if not totalHistory and not row.crate.bound then
        local hint=market and T("Пока нет сопоставимых прошлых сдач.","No comparable past turn-in prices yet.")
            or T("Для истории пока не определена зона или игровой мир.","History needs a known realm and auction zone.")
        GameTooltip:AddLine(hint,.72,.75,.78,true)
    end
    if mode=="cache" then
        GameTooltip:AddLine(T("Auctionator: оценка без проверки остатков.","Auctionator: estimate, stock not checked."),1,.8,.48)
    end
    if row.crate.questID then
        GameTooltip:AddLine(T("Задание ","Quest ")..row.crate.questID,.75,.75,.75)
        if row.crate.delivery then
            GameTooltip:AddLine(T("Сдать Докими у Перекрёстка.","Deliver to Dokimi near the Crossroads."),1,.82,0)
        else
            GameTooltip:AddLine(T("Для сдачи нужны и бланк, и заказанный товар.","Turn in both the writ and the requested goods."),.75,.75,.75)
        end
    else
        GameTooltip:AddLine(T("Для сдачи нужен один набор.","Choose one bundle per crate."),.75,.75,.75)
    end
    GameTooltip:Show()
end
local render
local visibleRows={}
local function rowHeight() return quests() and 57 or 39 end
local drawnFirst,drawnLast
local function drawRows(offset)
    local height=rowHeight()
    local function amount(v, incomplete)
        if not v then return "—" end
        if mode=="cache" then return "|cffffd07b"..money(v,true).."|r" end
        return money(v,true)..(incomplete and "*" or "")
    end
    local first=math.floor(offset/height)+1
    local last=math.min(#visibleRows,first+math.ceil(scroll:GetHeight()/height))
    if first==drawnFirst and last==drawnLast then return end
    drawnFirst,drawnLast=first,last
    local count=0
    for i=first,last do
        local entry=visibleRows[i]
        count=count+1
        local row,option=entry.row,entry.option
        local w=widgets[count]
        if not w then
            w=CreateFrame("Button",nil,inner)
            w:SetWidth(744)
            w:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
            w.shade=w:CreateTexture(nil,"BACKGROUND")
            w.shade:SetAllPoints()
            w.toggle=button(w,"+",21,4,-2,function()
                local r=w.result
                if sortBy=="name" and r and not w.option then
                    local id=r.crate[1]
                    expanded[id]=not expanded[id]
                    render()
                end
            end)
            w.toggle:SetHeight(20)
            w.a=front(w,"",181,30,-4)
            w.place=front(w,"",710,30,-37,"GameFontHighlight")
            w.place:SetTextColor(.77,.85,.80)
            w.l=front(w,"",29,215,-8)
            w.b=front(w,"",190,247,-4)
            for _,label in ipairs({w.a,w.b}) do
                label:SetWordWrap(true)
                label:SetMaxLines(2)
            end
            w.c=front(w,"",94,444,-8)
            w.d=front(w,"",97,542,-8)
            w.e=front(w,"",101,641,-6)
            w.history=front(w,"",302,440,-23,"GameFontHighlightSmall")
            w.history:SetJustifyH("RIGHT")
            for _,col in ipairs({w.c,w.d,w.e}) do col:SetJustifyH("RIGHT") end
            w:SetScript("OnEnter",function()
                tooltip(w)
            end)
            w:SetScript("OnLeave",function() GameTooltip:Hide() end)
            widgets[count]=w
        end
        w:SetHeight(height)
        w:SetPoint("TOPLEFT",inner,"TOPLEFT",0,-(i-1)*height)
        w.place:SetShown(quests())
        if quests() then
            w.place:SetText(M.turnInText(row.crate,ru and 4 or 3) or T("Место сдачи не подтверждено","Turn-in location unconfirmed"))
        end
        w.history:SetText(rowHistory(row,option) or "")
        w.result,w.option=row,option
        if option then
            w.toggle:Hide()
            w.shade:SetColorTexture(.29,.21,.12,.24)
            w.a:SetText(""); w.l:SetText(""); w.c:SetText("")
            w.b:SetText("    "..labelOpt(option.opt))
            w.d:SetText(amount(option.price))
            local total=row.box and option.price and row.box+option.price or nil
            w.e:SetText(amount(total))
        else
            if sortBy=="name" and not quests() then
                w.toggle:SetText(expanded[row.crate[1]] and "−" or "+"); w.toggle:Show()
            else w.toggle:Hide() end
            w.shade:SetColorTexture(.56,.53,.46,i%2==0 and .09 or .025)
            w.a:SetText(row.label)
            w.l:SetText(tostring(row.crate[2]))
            if row.crate.delivery then
                w.b:SetText(name(row.crate.delivery))
            elseif quests() then
                w.b:SetText(labelOpt(row.crate[5][1]))
            elseif row.best then
                w.b:SetText(labelOpt(row.best))
            else
                w.b:SetText(row.allMat and mode=="live" and T("Нет лотов","No stock") or "")
            end
            w.c:SetText(row.owned and "×"..row.owned or row.crate.bound and T("Персональный","Soulbound") or money(row.box,true))
            w.d:SetText(amount(row.mat,not row.allMat))
            w.e:SetText(amount(row.total,not row.all))
        end
        w:Show()
    end
    for i=count+1,#widgets do widgets[i]:Hide() end
end
render=function()
    if not pane or not pane:IsVisible() then return end
    for dataset,b in pairs(sections) do
        b:SetEnabled(not job and dataset~=catalog)
    end
    itemHeader:SetText(quests() and T("Что сдать","Requested goods") or T("Дешёвый набор","Cheapest fill"))
    headers.fill.label=quests() and T("Товар","Goods") or T("Набор","Fill")
    footer:SetText(quests() and T("Итого за одну сдачу. В режиме «В сумках» бланк уже учтён.","Total per turn-in. In Bags mode excludes the owned writ.")
        or T("Наведи курсор на ящик, чтобы увидеть цены всех наборов.  * Данные неполные.","Hover over a crate for bundle prices.  * Incomplete data."))
    bagButton:SetText(bagsOnly and T("Только сумки","Bags only") or T("В сумках","In bags"))
    bagButton:SetEnabled(not job and not not bagAPI())
    boxHeader:SetText(bagsOnly and T("В сумках","In bags") or entryLabel())
    filter:SetEnabled(not job and not bagsOnly)
    filter:SetText(levelOnly and T("Мой уровень","My level") or T("Все уровни","All levels"))
    scan:SetText(job and T("Остановить","Stop") or T("Обновить цены","Refresh prices"))
    sourceButton:SetText(mode=="cache" and "[Auctionator]" or "Auctionator")
    sourceButton:SetEnabled(not job and type(cacheAPI())=="function")
    if mode=="cache" then
        status:SetText(string.format(T("Auctionator: %d / %d цен. Оценка по сохранённым ценам.",
            "Auctionator: %d / %d prices. Cached estimates; stock not checked."),cacheCount,cacheTotal))
    elseif job then
        status:SetText(string.format(T("Ответы: %d / %d    С ценой: %d    Пропущено: %d","Checked %d / %d    Priced: %d    Skipped: %d"),job.checked,#job.ids,job.priced,job.missed))
    elseif doneAt then
        local looked=doneAt.checked
        status:SetText(string.format(T("Проверено: %d из %d, %s. Пропущено: %d.","Checked %d of %d at %s. Skipped: %d."),looked,doneAt.count,doneAt.time,doneAt.missed))
        if doneAt.issue then status:SetText(doneAt.issue.." ("..looked.."/"..doneAt.count..")") end
    else
        status:SetText(T("Нажми «Обновить цены», чтобы получить цены этого аукциона.","Click Scan to get prices from this auction house."))
    end
    for id,h in pairs(headers) do
        h:SetText(h.label..(id==sortBy and (descending and " |TInterface\\Buttons\\Arrow-Down-Down:10|t" or " |TInterface\\Buttons\\Arrow-Up-Up:10|t") or ""))
    end
    local rows=M.visible(M.rank(catalog,data(),maxLevel(),sortBy,descending,ru and 4 or 3,query,bagsOnly and bags or nil),expanded,sortBy)
    emptyState:SetShown(#rows==0)
    emptyState:SetText(bagsOnly and next(bags)==nil and T("В сумках нет предметов из этого списка.",
        "No items from this list in your bags.") or T("Нет совпадений.","No matching entries."))
    visibleRows=rows
    drawnFirst,drawnLast=nil,nil
    inner:SetHeight(math.max(1,#rows*rowHeight()))
    scroll:UpdateScrollChildRect()
    local max=scroll:GetVerticalScrollRange()
    if max and scroll:GetVerticalScroll()>max then scroll:SetVerticalScroll(max) end
    drawRows(scroll:GetVerticalScroll())

end
local function stop()
    if ticker then ticker:Cancel(); ticker=nil end
    if job then
        doneAt={count=#job.ids,checked=job.checked,missed=job.missed,issue=job.issue,time=date("%H:%M")}
        job=nil
    end
    render()
end
local function advance(missed)
    if missed then
        job.missed=job.missed+1
        job.consecutiveMisses=job.consecutiveMisses+1
    else
        job.checked=job.checked+1
        job.consecutiveMisses=0
    end
    if job.consecutiveMisses>=3 then
        job.issue=T("Три неполных ответа подряд","Three incomplete searches")
        stop()
        return
    end
    job.i=job.i+1
    job.retried,job.kind,job.mark,job.wait,job.page=nil,nil,nil,nil,0
    job.lastPhase=GetTime()
    if not job.ids[job.i] then stop() else render() end
end
local function receive(kind, key)
    if not job or not job.wait then return end
    local id=job.ids[job.i]
    local receivedID
    if kind=="commodity" and type(key)=="number" then receivedID=key
    elseif kind=="item" and type(key)=="table" then receivedID=key.itemID end
    if id~=receivedID or (job.kind and kind~=job.kind) then return end
    if kind=="item" then
        local requested=job.requestKey
        if not requested or (key.itemSuffix or 0)~=(requested.itemSuffix or 0)
            or (key.itemLevel or 0)~=(requested.itemLevel or 0)
            or (key.battlePetSpeciesID or 0)~=(requested.battlePetSpeciesID or 0) then return end
    end
    job.kind,job.mark=kind,key
    job.wait=nil
    job.lastPhase=GetTime()
end
local function full()
    return job.kind=="commodity" and AH.HasFullCommoditySearchResults(job.mark)
        or job.kind=="item" and AH.HasFullItemSearchResults(job.mark)
end
local function saveBook(id)
    local isCommodity=job.kind=="commodity"
    local key=job.mark
    local n=isCommodity and AH.GetNumCommoditySearchResults(key) or AH.GetNumItemSearchResults(key)
    local lots,seen={},{}
    local uncertain=false
    for i=1,n do
        local lot
        if isCommodity then lot=AH.GetCommoditySearchResultInfo(key,i)
        else lot=AH.GetItemSearchResultInfo(key,i) end
        if not lot then return false end
        local quantity,price=lot.quantity,lot.buyoutAmount
        if isCommodity then
            price=lot.unitPrice
            quantity=(quantity or 0)-(lot.numOwnerItems or 0)
            -- The API does not expose a count for alts in a mixed bucket.
            if lot.containsAccountItem then
                local owners=lot.totalNumberOfOwners or (lot.owners and #lot.owners)
                local ownSellers=lot.containsOwnerItem and 2 or 1
                if quantity>0 and (not owners or owners>ownSellers) then uncertain=true end
                quantity=0
            end
            if lot.itemID and lot.itemID~=id then quantity=0 end
        elseif lot.containsOwnerItem or lot.containsAccountItem or (lot.itemKey and lot.itemKey.itemID~=id) then
            quantity=0
        else
            quantity=quantity or 1
        end
        if type(price)=="number" and price>0 and quantity>0 then
            if isCommodity or not lot.auctionID or not seen[lot.auctionID] then
                lots[#lots+1]={quantity,price}
                if not isCommodity and lot.auctionID then seen[lot.auctionID]=true end
            end
        end
    end
    if isCommodity then table.sort(lots,function(a,b) return a[2]<b[2] end) end
    local book=M.compactBook(id,{commodity=isCommodity,lots=lots,uncertain=uncertain,time=date("%H:%M")})
    books[id]=book
    if market then
        if uncertain then observations[id]=nil else observations[id]=book.quotes end
    end
    if #lots>0 then job.priced=job.priced+1 end
    return true
end
local soon=0
local function tick()
    if not job then return end
    local id=job.ids[job.i]
    local now=GetTime()
    if job.kind and not job.wait and full() then
        local complete=saveBook(id)
        advance(not complete)
        return
    end
    if job.wait and now-job.lastPhase>12 then
        if job.retried then
            advance(true)
        else
            job.retried=true
            job.kind,job.wait,job.page=nil,nil,0
        end
        return
    end
    if job.wait or now<soon then return end
    if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then
        if now-job.lastPhase>45 then job.issue=T("Аукцион занят","Auction busy"); stop() end
        return
    end
    soon=now+.8
    local ok, result
    job.wait=true
    job.lastPhase=now
    if job.kind then
        if job.page>=100 then job.issue=T("Слишком много страниц","Page limit reached"); stop(); return end
        job.page=job.page+1
        if job.kind=="commodity" then ok,result=pcall(AH.RequestMoreCommoditySearchResults,job.mark)
        else ok,result=pcall(AH.RequestMoreItemSearchResults,job.mark) end
        if ok and result then job.wait=nil end
    else
        local order=Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0
        ok,result=pcall(function()
            local itemKey=AH.MakeItemKey(id)
            local info=AH.GetItemKeyInfo(itemKey)
            -- Match Blizzard's ID-wide equipment search, including suffix variants.
            local send=AH.SendSearchQuery
            local equipment=info and info.isEquipment
            if not info then
                local instant=C_Item and C_Item.GetItemInfoInstant
                local slot=instant and select(4,instant(id))
                equipment=(slot and slot~="") or (not slot and job.retried)
            end
            if equipment then send=AH.SendSellSearchQuery end
            job.requestKey=itemKey
            send(itemKey,{{sortOrder=order,reverseSort=false}},true)
        end)
    end
    if not ok then job.issue=tostring(result); stop() end
end
local function start()
    if job then stop(); return end
    if not AH or not AH.SendSearchQuery or not AH.SendSellSearchQuery or not AH.GetItemKeyInfo or not AH.MakeItemKey then
        status:SetText(T("Нет подходящего API аукциона.","The auction API is unavailable.")); return
    end
    if bagsOnly then readBags() end
    local ids,seen={},{}
    local function add(id)
        if not seen[id] then ids[#ids+1]=id; seen[id]=true end
    end
    local rows=M.rank(catalog,data(),maxLevel(),sortBy,descending,ru and 4 or 3,query,bagsOnly and bags or nil)
    for _,row in ipairs(rows) do
        for _,opt in ipairs(row.crate[5]) do add(opt[1]) end
        if not bagsOnly and not row.crate.bound then add(row.crate[1]) end
    end
    if #ids==0 then
        render()
        status:SetText(T("Нет доступных для поиска предметов.","No auctionable items to search.")); return
    end
    openHistory()
    mode="live"
    doneAt=nil
    -- Refresh only this filter. An unanswered request must not show a stale quote.
    for _,id in ipairs(ids) do books[id]=nil end
    job={checked=0,missed=0,consecutiveMisses=0,priced=0,ids=ids,i=1,page=0,lastPhase=GetTime()}
    ticker=C_Timer.NewTicker(.15,function()
        local ok,err=pcall(tick)
        if not ok and job then job.issue=tostring(err); stop() end
    end)
    render()
end
local function buildPane()
    content=pane
    local tableInset=content:CreateTexture(nil,"BACKGROUND")
    tableInset:SetColorTexture(.045,.037,.03,.75)
    tableInset:SetPoint("TOPLEFT",6,-76)
    tableInset:SetPoint("BOTTOMRIGHT",-6,26)
    local function switch(dataset)
        if job or catalog==dataset then return end
        snapshots[catalog]={books=books,doneAt=doneAt}
        catalog=dataset
        local state=snapshots[catalog] or {}
        books,doneAt=state.books or {},state.doneAt
        if mode=="cache" then readCache() end
        if bagsOnly then readBags() end
        searchBox:SetText("")
        scroll:SetVerticalScroll(0)
        render()
    end
    sections[M.crates]=button(content,T("Ящики","Crates"),89,12,-7,function() switch(M.crates) end)
    sections[M.quests]=button(content,T("Задания","Quests"),119,106,-7,function() switch(M.quests) end)
    bagButton=button(content,T("В сумках","In bags"),100,245,-7,function()
        if job or not bagAPI() then return end
        bagsOnly=not bagsOnly
        if bagsOnly then
            prevSort,prevDesc=sortBy,descending
            sortBy,descending="fill",false
            readBags()
        else
            sortBy,descending=prevSort,prevDesc
        end
        scroll:SetVerticalScroll(0)
        render()
    end)
    scan=button(content,T("Обновить цены","Refresh prices"),139,481,-7,start)
    sourceButton=button(content,"Auctionator",123,350,-7,function()
        if job then return end
        if mode=="cache" then mode="live"
        else readCache(); mode="cache" end
        scroll:SetVerticalScroll(0)
        render()
    end)
    filter=button(content,T("Все уровни","All levels"),115,627,-7,function()
        if job then return end
        levelOnly=not levelOnly
        scroll:SetVerticalScroll(0)
        render()
    end)
    status=front(content,"",743,15,-39)
    searchBox=CreateFrame("EditBox",nil,content,"InputBoxTemplate")
    searchBox:SetSize(180,20)
    searchBox:SetPoint("TOPLEFT",590,-40)
    searchBox:SetAutoFocus(false)
    searchBox:SetMaxLetters(60)
    local placeholder=front(searchBox,T("Поиск","Search"),165,0,-3,"GameFontDisable")
    searchBox:SetScript("OnTextChanged",function(self)
        query=self:GetText() or ""
        if query=="" then placeholder:Show() else placeholder:Hide() end
        if scroll then scroll:SetVerticalScroll(0); render() end
    end)
    searchBox:SetScript("OnEscapePressed",function(self) self:SetText(""); self:ClearFocus() end)
    searchBox:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    status:SetWidth(560)
    local specs={{"name",T("Название","Name"),211,16},
        {false,T("Ур.","Lvl"),29,224},{"goods",T("Дешёвый набор","Cheapest fill"),191,257},
        {"box",T("Пустой ящик","Empty crate"),94,452},
        {"fill",T("Набор","Fill"),98,550},{"total",T("Итого","Total"),101,650}}
    for _,h in ipairs(specs) do
        local id,label,width,x=unpack(h)
        if id=="box" then
            boxHeader=front(content,label,width,x,-85,"GameFontNormal")
            boxHeader:SetJustifyH("RIGHT")
        elseif id=="goods" then
            itemHeader=front(content,label,width,x,-85,"GameFontNormal")
        elseif id then
            local b=CreateFrame("Button",nil,content)
            b:SetPoint("TOPLEFT",x,-78)
            b:SetSize(width-4,22)
            local text=front(b,label,width-4,0,-6,"GameFontNormal")
            if id~="name" then text:SetJustifyH("RIGHT") end
            b:SetFontString(text)
            b:SetScript("OnClick",function()
                if sortBy==id then descending=not descending
                else sortBy,descending=id,false end
                scroll:SetVerticalScroll(0)
                render()
            end)
            b.label=label
            headers[id]=b
        else
            front(content,label,width,x,-85,"GameFontNormal")
        end
    end
    scroll=CreateFrame("ScrollFrame","ForeverCrateCostsScroll",content,"UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT",10,-105)
    scroll:SetPoint("BOTTOMRIGHT",-31,30)
    inner=CreateFrame("Frame",nil,scroll)
    inner:SetSize(747,1)
    scroll:SetScrollChild(inner)
    scroll:HookScript("OnVerticalScroll",function(_,offset) drawRows(offset) end)
    footer=front(content,T("Наведи курсор на ящик, чтобы увидеть цены всех наборов.  * Данные неполные.",
        "Hover over a crate for bundle prices.  * Incomplete data."),750,0,0)
    footer:ClearAllPoints()
    footer:SetPoint("BOTTOMLEFT",content,"BOTTOMLEFT",15,7)
    emptyState=front(content,"",650,30,-137,"GameFontHighlight")
end
local function make()
    local root=AuctionHouseFrame
    if not root or tab then return end
    local title=T("Ящики","Crates")
    pane=CreateFrame("Frame",nil,root)
    pane:Hide()
    pane:SetPoint("TOPLEFT",root.AuctionsFrame,"TOPLEFT")
    pane:SetPoint("BOTTOMRIGHT",root.AuctionsFrame,"BOTTOMRIGHT")

    pane:SetScript("OnShow",function()
        openHistory()
        if not content then buildPane() end
        if type(cacheAPI())=="function" then
            if mode=="cache" or not doneAt then readCache() end
            if not doneAt and cacheCount>0 then mode="cache" end
        elseif mode=="cache" then mode="live" end
        if bagsOnly then readBags() end
        render()
    end)
    pane:SetScript("OnHide",function()
        GameTooltip:Hide()
        if searchBox then searchBox:ClearFocus() end
        if job then stop() end
    end)

    local lib=LibStub and LibStub("LibAHTab-1-0",true)
    if lib then
        lib:CreateTab("ForeverCrateCosts",pane,title,title)
        tab=lib:GetButton("ForeverCrateCosts")
        tab:SetScript("OnClick",function()
            if not pane:IsVisible() then lib:SetSelected("ForeverCrateCosts") end
        end)
    else
        local displayMode={"ForeverCrateCostsPage"}
        root.ForeverCrateCostsPage=pane
        AuctionHouseFrameDisplayMode.ForeverCrateCosts=displayMode
        tab=CreateFrame("Button","ForeverCrateCostsTab",root,"AuctionHouseFrameDisplayModeTabTemplate")
        tab.displayMode=displayMode
        tab:SetText(title)
        local index=#root.Tabs
        root.tabsForDisplayMode[displayMode]=index
        tab:SetID(index)
        PanelTemplates_SetNumTabs(root,index)
        if tab:GetNumPoints()==0 then
            tab:SetPoint("TOPLEFT",root.Tabs[index-1],"TOPRIGHT",-14,0)
        end
        PanelTemplates_TabResize(tab,20,nil,70)
        PanelTemplates_UpdateTabs(root)
        hooksecurefunc(root,"UpdateTitle",function()
            if root:GetDisplayMode()==displayMode then root:SetTitle(title) end
        end)
    end
end
SLASH_FOREVERCRATECOSTS1="/fcc"
SlashCmdList.FOREVERCRATECOSTS=function()
    if AuctionHouseFrame and AuctionHouseFrame:IsShown() then
        make()
        if pane:IsVisible() then
            AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
        else
            tab:Click()
        end
    else
        print(T("Ящики: сначала открой аукцион.","Crates: open the auction house first."))
    end
end
local events = {
    AUCTION_HOUSE_SHOW=true, AUCTION_HOUSE_CLOSED=true, PLAYER_LOGOUT=true, BAG_UPDATE_DELAYED=true,
    COMMODITY_SEARCH_RESULTS_ADDED="commodity", COMMODITY_SEARCH_RESULTS_UPDATED="commodity",
    ITEM_SEARCH_RESULTS_ADDED="item", ITEM_SEARCH_RESULTS_UPDATED="item",
}
for ev in pairs(events) do frame:RegisterEvent(ev) end
frame:SetScript("OnEvent",function(_,ev,key)
    if ev=="AUCTION_HOUSE_SHOW" then C_Timer.After(0,make)
    elseif ev=="AUCTION_HOUSE_CLOSED" or ev=="PLAYER_LOGOUT" then
        closeHistory()
        if job then stop() end
        books,doneAt,snapshots={},nil,{}
    elseif ev=="BAG_UPDATE_DELAYED" then
        if bagsOnly and pane and pane:IsVisible() then readBags(); render() end
    else receive(events[ev],key) end
end)
