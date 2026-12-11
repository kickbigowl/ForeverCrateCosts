local _, M = ...
local ru = GetLocale() == "ruRU"
local function T(a,b) return ru and a or b end
local function name(r) return r[ru and 4 or 3] end
local coinString = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetCoinTextureString
local function money(v, compact)
    if v == nil then return "—" end
    if v==0 then return ru and "0 м" or "0c" end
    v=math.floor(v)
    local g,s,c=math.floor(v/10000),math.floor(v/100)%100,v%100
    if coinString then
        if compact and g>=1000 then return (s+c>0 and "~" or "")..coinString(g*10000,11) end
        return coinString(v,11)
    end
    local suffix=ru and {Gold="з",Silver="с",Copper="м"} or {Gold="g",Silver="s",Copper="c"}
    local function coin(n,kind) return n..suffix[kind].." " end
    if compact and g>=1000 then return (s+c>0 and "~" or "")..coin(g,"Gold") end
    if g>0 then return coin(g,"Gold")..coin(s,"Silver")..coin(c,"Copper") end
    if s>0 then return coin(s,"Silver").." "..coin(c,"Copper") end
    return coin(c,"Copper")
end
local AH = C_AuctionHouse
local frame = CreateFrame("Frame")
local pane, content, tab, scan, filter, sourceButton, status, inner, scroll
local widgets, books = {}, {}
local diagnostics={renders=0,bagReads=0,renderMs=0,bagMs=0,cacheMs=0,enabled=false}
local function clock() return debugprofilestop and debugprofilestop() or GetTime()*1000 end
local sortBy, descending, query = "total", false, ""
local expanded, headers = {}, {}
local searchBox, bagButton, emptyState
local bagsOnly, bags = false, {}
local catalog=M.crates
local sections, snapshots={},{}
local itemHeader, footer
local readyOnly, readyButton, retryButton, repButton=false
local planButton, planPanel, planPage, planRows, planPrev, planNext, planPageText
local plan, selection, start, planHint
local pageSize=8
local function quests() return catalog==M.quests end
local function entryLabel()
    return quests() and T("Бланк","Writ / item") or T("Пустой ящик","Empty crate")
end
local prevSort, prevDesc
local function bagAPI()
    return C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo
end
local function readBags()
    if not bagAPI() then bags={}; return end
    local started=diagnostics.enabled and clock()
    local idx=Enum and Enum.BagIndex
    local first=idx and idx.Backpack or 0
    local last=idx and (idx.ReagentBag or idx.Bag_4) or NUM_BAG_SLOTS or 4
    bags=M.bagCounts(C_Container,first,last,catalog,M.tracked)
    if started then diagnostics.bagReads=diagnostics.bagReads+1; diagnostics.bagMs=diagnostics.bagMs+clock()-started end
end
function M.readBank()
    M.bankCounts=nil
    if not M.bankOpen or not bagAPI() then return end
    local idx=Enum and Enum.BagIndex or {}
    local totals={}
    for _,k in ipairs({"Bank","BankBag_1","BankBag_2","BankBag_3","BankBag_4","BankBag_5","BankBag_6","BankBag_7","CharacterBankTab_1","CharacterBankTab_2","CharacterBankTab_3","CharacterBankTab_4","CharacterBankTab_5","CharacterBankTab_6"}) do
        local id=idx[k]
        if id and not totals[id] then totals[id]=true end
    end
    M.bankCounts={}
    for id in pairs(totals) do
        for slot=1,C_Container.GetContainerNumSlots(id) or 0 do
            local item=C_Container.GetContainerItemInfo(id,slot)
            if item and M.tracked[item.itemID] then M.bankCounts[item.itemID]=(M.bankCounts[item.itemID] or 0)+(item.stackCount or 1) end
        end
    end
end
local job, doneAt, ticker
local cached = {}
local cacheCount,cacheTotal = 0,0
local mode = "live"
local cacheDirty=true
local function readCache()
    if not cacheDirty then return end
    local started=diagnostics.enabled and clock()
    cached,cacheCount,cacheTotal={},0,0
    local seen={}
    local function add(id)
        if seen[id] then return end
        seen[id]=true
        cacheTotal=cacheTotal+1
        cached[id]=M.auctionator.price(id)
        if cached[id] then cacheCount=cacheCount+1 end
    end
    for _,entry in ipairs(catalog) do
        if not entry.bound then add(entry[1]) end
        for _,option in ipairs(entry[5]) do add(option[1]) end
    end
    for id,pick in pairs(selection or {}) do
        if not M.shoppingEntries[id].bound then add(id) end
        local opt=M.pickOption(M.shoppingEntries[id],pick.option)
        if opt then add(opt[1]) end
    end
    cacheDirty=false
    if started then diagnostics.cacheMs=diagnostics.cacheMs+clock()-started end
end
local function data()
    return mode=="cache" and cached or books
end
local levelOnly = false
local characterLevel=0
local function maxLevel() return levelOnly and not bagsOnly and characterLevel or 100 end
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
    local b=CreateFrame("Button",nil,parent,"ColumnDisplayButtonShortTemplate")
    b:SetSize(width,19)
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
    market=M.marketKey()
    visits=market and M.storage().markets[market] or {}
end
local function closeHistory()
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
    local source=mode=="live" and "targeted" or "auctionator"
    local stats=M.scanStats(visits,source,M.historyRowCost,row.crate,nil,selection)
    return meanText(stats.mean,stats.count,stats.last)
end

local function itemAverage(id,q)
    local stats=M.scanStats(visits,mode=="live" and "targeted" or "auctionator",M.historyItemCost,id,q)
    return stats.mean,stats.count
end
local states=ru and {current="сегодня",stale="устаревшая",undated="возраст неизвестен"} or {current="today",stale="stale",undated="unknown age"}
local function writLabel(state)
    if state=="completed" then return T("Сдано","Completed") end
    if state=="unknown" then return T("Статус неизвестен","Status unknown") end
end
local function tooltip(w)
    local row = w.result
    if not row then return end
    GameTooltip:SetOwner(w,"ANCHOR_CURSOR")
    GameTooltip:SetText(name(row.crate),1,.82,0,true)
    local writLabelText=writLabel(row.writState)
    if writLabelText then GameTooltip:AddLine(writLabelText,1,.82,0) end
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
        local mean,count=itemAverage(row.crate[1],1)
        local comparison=meanText(mean,count,mode=="live" and box and not box.uncertain and row.box)
        if comparison then GameTooltip:AddLine("    "..comparison,.83,.88,.92,true) end
    end
    local selection=w.option
    local full,missing=row.market,row.shortfall
    if selection then full,missing=selection.market,selection.shortfall end
    if writLabelText then missing=nil end
    if not writLabelText and not selection and row.missingOption then GameTooltip:AddLine(T("Дешевле докупить: ","Lowest shortfall: ")..labelOpt(row.missingOption)) end
    GameTooltip:AddLine(T("Полная стоимость: ","Full value: ")..money(full))
    GameTooltip:AddLine(T("Докупить: ","To buy: ")..money(missing))
    if full and missing then GameTooltip:AddLine(T("Экономия на покупке: ","Purchase saving: ")..money(math.max(0,full-missing))) end
    GameTooltip:AddLine(T("В сумках / можно сдать: ","Owned / ready to turn in: ")..row.haveBox.." / "..row.ready)
    local bank=M.bankCounts and M.bankCounts[row.crate[1]]
    if bank then GameTooltip:AddLine(T("В банке: ","Bank: ")..bank) end
    local stats=M.scanStats(visits,mode=="live" and "targeted" or "auctionator",M.historyRowCost,row.crate,nil,selection and selection.opt)
    if stats.count>0 then
        GameTooltip:AddLine(T("Медиана / мин. / макс.: ","Median / min / max: ")..money(stats.median).." / "..money(stats.min).." / "..money(stats.max))
        GameTooltip:AddLine(T("Обновлено: ","Updated: ")..date("%d.%m %H:%M",stats.time))
        if stats.delta then GameTooltip:AddLine(T("Изменение: ","Change: ")..(stats.delta<0 and "-" or "+")..money(math.abs(stats.delta))) end
    end
    if row.crate.rep then
        local per100=row.repCost and math.floor(row.repCost+.5)
        GameTooltip:AddLine(string.format(T("Базовая репутация: %d · За 100 реп.: %s","Base reputation: %d · Per 100 rep: %s"),row.crate.rep,money(per100)))
    end
    local totalHistory=rowHistory(row,w.option)
    if totalHistory then
        GameTooltip:AddLine(T("Стоимость сдачи · ","Turn-in cost · ")..totalHistory,.83,.88,.92,true)
    end
    local options=w.option and {w.option.opt} or row.crate[5]
    for _,opt in ipairs(options) do
        local book=data()[opt[1]]
        local p=M.quote(book,opt[2])
        local held=bags[opt[1]] or 0
        local bankHeld=M.bankCounts and M.bankCounts[opt[1]]
        GameTooltip:AddLine(name(opt)..T(" · есть "," · owned ")..held..T(", нужно ещё ",", missing ")..math.max(0,opt[2]-held)..(bankHeld and T(", банк ",", bank ")..bankHeld or ""))
        if book and book.state then GameTooltip:AddLine((states[book.state] or book.state)..(book.age and " · "..book.age..T(" дн."," d") or "")) end
        if not p then
            local ref=M.referencePrice(opt[1],visits)
            if ref.state=="historical" then GameTooltip:AddLine(T("Историческая оценка: ","Historical estimate: ")..money(ref.unit*opt[2])) end
            if ref.state=="vendor" then GameTooltip:AddLine(T("Торговец, за штуку: ","Vendor, per unit: ")..money(ref.unit)) end
        end
        local missing=book and book.uncertain and T("часть лотов не учтена","some lots excluded") or mode=="cache" and T("нет сохранённой цены","no cached price") or book and T("не хватает лотов","insufficient stock") or T("не проверено","not checked")
        local stamp=book and book.time and ("  ("..book.time..")") or ""
        GameTooltip:AddDoubleLine(labelOpt(opt),p and money(p)..(book.uncertain and "*" or "")..stamp or missing,1,1,1,.8,.9,.85)
        local mean,count=itemAverage(opt[1],opt[2])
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
local function changePick(row,option)
    if not M.canPlan(row.crate) then return end
    local id=row.crate[1]
    if selection[id] and not option then selection[id]=nil
    else
        local opt=option and option.opt or row.missingOption or row.best or row.crate[5][1]
        selection[id]={count=selection[id] and selection[id].count or 1,option=opt and opt[1]}
    end
    cacheDirty=true
    if mode=="cache" then readCache() end
    render()
end

local function auctionSearch(item)
    if not item or item.bound then return end
    local root=AuctionHouseFrame
    root:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
    if root:SetSearchText(item.name) then root.SearchBar:StartSearch() end
end

local function drawPlan()
    local lines=#plan.entries+#plan.items
    local pages=math.max(1,math.ceil(lines/pageSize))
    planPage=math.min(pages,math.max(1,planPage))
    planPrev:SetEnabled(planPage>1)
    planNext:SetEnabled(planPage<pages)
    planPageText:SetText(planPage.." / "..pages)
    planHint:SetText(lines==0 and T("Список пуст. Отметьте ящики или заказы в таблице.","Select crates or writs in the table.") or "")
    for i,w in ipairs(planRows) do
        local index=(planPage-1)*pageSize+i
        local entry=plan.entries[index]
        local item=plan.items[index-#plan.entries]
        w.entry,w.item=entry,item
        w:SetShown(entry~=nil or item~=nil)
        w.minus:SetShown(entry~=nil); w.plus:SetShown(entry~=nil and not M.shoppingEntries[entry.id].rep)
        if entry then
            w.label:SetText(entry.count.." × "..entry.name)
            w.detail:SetText(entry.option and labelOpt(entry.option) or "")
        elseif item then
            w.label:SetText(item.name)
            w.detail:SetText(string.format(T("Нужно %d · Есть %d · Докупить %d","Need %d · Have %d · Buy %d"),item.need,item.have,item.missing).."   "..money(item.cost,true))
        end
    end
end

local function scanProgress()
    local label=M.itemLabels[job.ids[job.i]]
    status:SetText(string.format(T("%d/%d · %s · %s · Пропуски: %d","%d/%d · %s · %s · Skipped: %d"),
        job.checked+job.missed,#job.ids,label and name(label) or "",job.phase or T("В очереди","Queued"),job.missed))
end

local visibleRows={}
local function rowHeight()
    return (quests() or #visits>0) and 34 or 22
end

local function itemIcon(parent, x)
    local icon=parent:CreateTexture(nil,"ARTWORK")
    icon:SetSize(16,16)
    icon:SetPoint("TOPLEFT",x,-3)
    return icon
end

local function showIcon(icon, itemID)
    if not itemID then icon:Hide(); return end
    local texture=C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)
    icon:SetTexture(texture or 134400)
    icon:Show()
end
local drawnFirst,drawnLast
local function drawRows(offset)
    local height=rowHeight()
    local function amount(v, incomplete)
        if not v then return "—" end
        if mode=="cache" then return money(v,true) end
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
            w.toggle=CreateFrame("Button",nil,w)
            w.toggle:SetSize(16,19)
            w.toggle:SetPoint("TOPLEFT",20,-1)
            local marker=front(w.toggle,"+",16,0,-3,"GameFontNormalSmall")
            marker:SetJustifyH("CENTER")
            w.toggle:SetFontString(marker)
            w.toggle:SetScript("OnClick",function()
                local r=w.result
                if r and not w.option then
                    local id=r.crate[1]
                    expanded[id]=not expanded[id]
                    render()
                end
            end)
            w.select=CreateFrame("CheckButton",nil,w,"UICheckButtonTemplate")
            w.select:SetSize(19,19)
            w.select:SetPoint("TOPLEFT",1,-1)
            w.select:SetScript("OnClick",function() changePick(w.result,w.option) end)
            w.itemIcon=itemIcon(w,37)
            w.goodsIcon=itemIcon(w,247)
            w.a=front(w,"",158,57,-4)
            w.place=front(w,"",412,38,-19,"GameFontHighlightSmall")
            w.place:SetTextColor(.69,.67,.61)
            w.l=front(w,"",27,218,-4,"GameFontHighlightSmall")
            w.b=front(w,"",172,268,-4)
            w.c=front(w,"",94,444,-4)
            w.d=front(w,"",97,542,-4)
            w.e=front(w,"",101,641,-4)
            w.history=front(w,"",285,457,-19,"GameFontHighlightSmall")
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
        local goods=option and option.opt or row.crate.delivery or (quests() and row.crate[5][1]) or row.best
        showIcon(w.itemIcon,not option and row.crate[1])
        showIcon(w.goodsIcon,goods and goods[1])
        w.place:SetShown(quests() and not option)
        if quests() then
            local place=M.turnInText(row.crate,ru and 4 or 3) or T("Место сдачи не подтверждено","Turn-in location unconfirmed")
            local label=writLabel(row.writState)
            w.place:SetText(label and label.." · "..place or place)
        end
        w.history:SetText(rowHistory(row,option) or "")
        w.result,w.option=row,option
        local picked=selection[row.crate[1]]
        local selectable=M.canPlan(row.crate)
        w.select:SetEnabled(selectable)
        w.select:SetChecked(selectable and picked and (not option or picked.option==option.opt[1]) or false)
        if option then
            w.toggle:Hide()
            w.shade:SetColorTexture(.32,.30,.26,.13)
            w.a:SetText(""); w.l:SetText(""); w.c:SetText("")
            w.b:SetText(labelOpt(option.opt))
            w.d:SetText(amount(option.price))
            w.e:SetText(amount(option.market))
            w.c:SetText(selectable and money(option.shortfall,true) or "—")
        else
            if #row.options>1 then
                w.toggle:SetText(expanded[row.crate[1]] and "−" or "+"); w.toggle:Show()
            else w.toggle:Hide() end
            w.shade:SetColorTexture(.50,.48,.44,i%2==0 and .035 or .005)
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
            w.c:SetText(selectable and money(row.shortfall,true) or "—")
            w.d:SetText(sortBy=="rep" and money(row.repCost and math.floor(row.repCost+.5),true) or amount(row.mat,not row.allMat))
            w.e:SetText(amount(row.market,not row.all))
        end
        w:Show()
    end
    for i=count+1,#widgets do widgets[i]:Hide() end
end
render=function()
    if not pane or not pane:IsVisible() then return end
    local started=diagnostics.enabled and clock()
    local settings=M.storage().settings
    settings.sort,settings.desc,settings.level,settings.bags=sortBy,descending,levelOnly,bagsOnly
    settings.expanded=expanded
    settings.ready=readyOnly
    for dataset,b in pairs(sections) do
        b:SetEnabled(not job and dataset~=catalog)
    end
    itemHeader:SetText(quests() and T("Что сдать","Requested goods") or T("Дешёвый набор","Cheapest fill"))
    headers.fill.label=quests() and T("Товар","Goods") or T("Набор","Fill")
    for id in pairs(selection) do
        if M.writState(M.shoppingEntries[id])=="completed" then selection[id]=nil end
    end
    plan=M.shoppingList(selection,bags,data(),ru and 4 or 3)
    footer:SetText(plan.count>0 and string.format(T("Сдач: %d · Докупить: %s","Turn-ins: %d · To buy: %s"),plan.count,plan.total and money(plan.total,true) or T("цена неизвестна","unknown cost")) or T("Отметьте ящики или заказы для покупки.","Select crates or writs to plan purchases."))
    planButton:SetText(planPanel:IsShown() and T("Закрыть список","Close list") or T("Список покупок","Shopping list"))
    if planPanel:IsShown() then drawPlan() end
    readyButton:SetText(readyOnly and T("[Можно сдать]","[Ready]") or T("Можно сдать","Ready"))
    readyButton:SetEnabled(not job and not planPanel:IsShown() and not not bagAPI())
    repButton:SetShown(quests()); repButton:SetEnabled(not job and not planPanel:IsShown())
    repButton:SetText(sortBy=="rep" and T("[За 100 реп.]","[Per 100 rep]") or T("За 100 реп.","Per 100 rep"))
    if sortBy=="rep" then headers.fill.label=T("За 100 реп.","Per 100 rep") end
    retryButton:SetShown(not job and doneAt and #doneAt.failed>0 or false)
    if doneAt then retryButton:SetText(string.format(T("Повторить: %d","Retry: %d"),#doneAt.failed)) end
    bagButton:SetText(bagsOnly and T("Только сумки","Bags only") or T("В сумках","In bags"))
    bagButton:SetEnabled(not job and not not bagAPI())
    headers.shortfall.label=T("Докупить","To buy")
    filter:SetEnabled(not job and not bagsOnly)
    filter:SetText(levelOnly and T("Мой уровень","My level") or T("Все уровни","All levels"))
    scan:SetText(job and T("Остановить","Stop") or T("Обновить цены","Refresh prices"))
    sourceButton:SetText(mode=="cache" and "[Auctionator]" or "Auctionator")
    sourceButton:SetEnabled(not job and M.auctionator.available())
    if mode=="cache" then
        status:SetText(string.format(T("Auctionator: %d / %d цен. Оценка по сохранённым ценам.",
            "Auctionator: %d / %d prices. Cached estimates; stock not checked."),cacheCount,cacheTotal))
    elseif job then
        scanProgress()
    elseif doneAt then
        local looked=doneAt.checked
        status:SetText(string.format(T("Проверено: %d из %d, %s. Пропущено: %d.","Checked %d of %d at %s. Skipped: %d."),looked,doneAt.count,doneAt.time,doneAt.missed))
        if doneAt.issue then status:SetText(doneAt.issue.." ("..looked.."/"..doneAt.count..")") end
    else
        status:SetText(M.auctionator.available() and T("Нажми «Обновить цены», чтобы проверить лоты.","Refresh prices to check listings.") or T("Auctionator недоступен. «Обновить цены» проверит выбранные предметы.","Auctionator unavailable. Refresh prices checks selected items."))
    end
    for id,h in pairs(headers) do
        h:SetText(h.label..((id==sortBy or (id=="fill" and sortBy=="rep")) and (descending and " |TInterface\\Buttons\\Arrow-Down-Down:10|t" or " |TInterface\\Buttons\\Arrow-Up-Up:10|t") or ""))
    end
    local rows=M.visible(M.rank(catalog,data(),maxLevel(),sortBy,descending,ru and 4 or 3,query,bagsOnly and bags or nil,bags,readyOnly,characterLevel),expanded,sortBy)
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
    if started then diagnostics.renders=diagnostics.renders+1; diagnostics.renderMs=diagnostics.renderMs+clock()-started end

end
local function stop()
    if ticker then ticker:Cancel(); ticker=nil end
    if job then
        if job.issue and job.ids[job.i] and job.failed[#job.failed]~=job.ids[job.i] then
            job.failed[#job.failed+1]=job.ids[job.i]
        end
        doneAt={failed=job.failed,count=#job.ids,checked=job.checked,missed=#job.failed,issue=job.issue,lastMiss=job.lastMiss,time=date("%H:%M")}
        job=nil
    end
    render()
end
local function advance(missed,reason)
    if missed then
        job.failed[#job.failed+1]=job.ids[job.i]
        job.lastMiss=string.format("%s (#%d)",reason or T("Неполные данные","Incomplete data"),job.ids[job.i])
        job.missed=job.missed+1
        job.consecutiveMisses=job.consecutiveMisses+1
    else
        job.checked=job.checked+1
        job.consecutiveMisses=0
    end
    if job.consecutiveMisses>=3 then
        job.issue=job.lastMiss
        stop()
        return
    end
    job.i=job.i+1
    job.retried,job.kind,job.mark,job.wait,job.page=nil,nil,nil,nil,0
    job.requestKey,job.keySince,job.phase=nil,nil,nil
    job.lastPhase=GetTime()
    if not job.ids[job.i] then
        if job.missed==0 and market and next(observations) then
            local store=M.storage()
            store.sequence=store.sequence+1
            M.recordScan(market,"targeted/"..store.sequence,"targeted",observations,GetServerTime())
            openHistory()
        end
        stop()
    else
        if not job.renderPending then
            local current=job
            job.renderPending=true
            C_Timer.After(.15,function()
                if job==current then current.renderPending=false; render() end
            end)
        end
    end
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
    job.phase=T("Чтение лотов","Reading listings")
    scanProgress()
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
    local book=M.compactBook(id,{commodity=isCommodity,lots=lots,uncertain=uncertain,time=date("%H:%M")},job.needs[id])
    books[id]=book
    if market then
        if not uncertain then
            local q={[1]=book.quotes[1]}
            for amount in pairs(M.quantities[id]) do q[amount]=book.quotes[amount] end
            observations[id]=q
        end
    end
    if #lots>0 then job.priced=job.priced+1 end
    return true
end
local soon=0
local function tick()
    if not job then return end
    local id=job.ids[job.i]
    local now=GetTime()
    if job.kind and not job.wait then
        local loaded=not AH.HasSearchResults or AH.HasSearchResults(job.requestKey)
        if loaded and full() then
            advance(not saveBook(id))
            return
        end
        local quantity=job.kind=="commodity" and AH.GetCommoditySearchResultsQuantity or AH.GetItemSearchResultsQuantity
        if not loaded or (quantity and quantity(job.mark)==0) then
            if job.retried then advance(true,T("Пустой неполный ответ","Empty incomplete response")); return end
            job.retried=true
            job.kind,job.mark,job.page=nil,nil,0
        end
    end
    if job.wait and now-job.lastPhase>12 then
        if job.retried then
            advance(true,T("Нет ответа на запрос","No search response"))
        else
            job.retried=true
            job.kind,job.mark,job.wait,job.page=nil,nil,nil,0
        end
        return
    end
    if job.wait or now<soon then return end
    if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then
        if job.phase~=T("Ожидание аукциона","Waiting for auction") then job.phase=T("Ожидание аукциона","Waiting for auction"); scanProgress() end
        if now-job.lastPhase>45 then job.issue=T("Аукцион занят","Auction busy"); stop() end
        return
    end
    local info
    if not job.kind then
        job.requestKey=job.requestKey or AH.MakeItemKey(id)
        info=AH.GetItemKeyInfo(job.requestKey)
        if not info then
            if not job.keySince then
                job.keySince=now
                job.phase=T("Загрузка предмета","Loading item")
                if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
                render()
            elseif now-job.keySince>15 then
                advance(true,T("Нет данных предмета","Item data unavailable"))
            end
            return
        end
    end
    soon=now+.8
    local ok,result
    job.wait=true
    job.lastPhase=now
    if job.kind then
        if job.page>=100 then job.issue=T("Слишком много страниц","Page limit reached"); stop(); return end
        job.page=job.page+1
        job.phase=T("Страница ","Page ")..(job.page+1)
        scanProgress()
        if job.kind=="commodity" then ok,result=pcall(AH.RequestMoreCommoditySearchResults,job.mark)
        else ok,result=pcall(AH.RequestMoreItemSearchResults,job.mark) end
        if ok and result then job.wait=nil end
    else
        local orders=Enum.AuctionHouseSortOrder
        local order=info.isCommodity and orders.Price or orders.Buyout
        local send=info.isEquipment and AH.SendSellSearchQuery or AH.SendSearchQuery
        job.keySince=nil
        job.phase=T("Запрос","Searching")
        scanProgress()
        ok,result=pcall(send,job.requestKey,{{sortOrder=order,reverseSort=false}},true)
    end
    if not ok then job.issue=tostring(result); stop() end
end
start=function(retryIds)
    if job then stop(); return end
    if not AH or not AH.SendSearchQuery or not AH.SendSellSearchQuery or not AH.GetItemKeyInfo or not AH.MakeItemKey then
        status:SetText(T("Нет подходящего API аукциона.","The auction API is unavailable.")); return
    end
    readBags()
    local ids,seen={},{}
    local function add(id)
        if not seen[id] then ids[#ids+1]=id; seen[id]=true end
    end
    local needs={}
    local currentPlan=M.shoppingList(selection,bags,data(),ru and 4 or 3)
    for _,item in ipairs(currentPlan.items) do
        needs[item.id]=item.missing
    end
    if retryIds then
        for _,id in ipairs(retryIds) do add(id) end
    elseif planPanel:IsShown() then
        for _,item in ipairs(currentPlan.items) do
            if item.missing>0 and not item.bound then add(item.id) end
        end
    else
        local rows=M.rank(catalog,data(),maxLevel(),sortBy,descending,ru and 4 or 3,query,bagsOnly and bags or nil,bags,readyOnly,characterLevel)
        for _,row in ipairs(rows) do
            for _,opt in ipairs(row.crate[5]) do add(opt[1]) end
            if not row.crate.bound then add(row.crate[1]) end
        end
    end
    if #ids==0 then
        render()
        status:SetText(T("Нет доступных для поиска предметов.","No auctionable items to search.")); return
    end
    openHistory()
    mode="live"
    observations={}
    doneAt=nil
    -- Refresh only this filter. An unanswered request must not show a stale quote.
    for _,id in ipairs(ids) do books[id]=nil end
    job={needs=needs,failed={},checked=0,missed=0,consecutiveMisses=0,priced=0,ids=ids,i=1,page=0,lastPhase=GetTime()}
    ticker=C_Timer.NewTicker(.15,function()
        local ok,err=pcall(tick)
        if not ok and job then job.issue=tostring(err); stop() end
    end)
    render()
end
local function buildPane()
    content=pane
    local tableInset=CreateFrame("Frame",nil,content,"InsetFrameTemplate")
    tableInset:SetFrameLevel(content:GetFrameLevel())
    tableInset:EnableMouse(false)
    tableInset:SetPoint("TOPLEFT",6,-64)
    tableInset:SetPoint("BOTTOMRIGHT",-6,26)
    local function switch(dataset)
        if job or catalog==dataset then return end
        snapshots[catalog]={doneAt=doneAt}
        catalog=dataset
        cacheDirty=true
        local state=snapshots[catalog] or {}
        doneAt=state.doneAt
        if not quests() and sortBy=="rep" then sortBy,descending="total",false end
        if mode=="cache" then readCache() end
        readBags()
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
            sortBy,descending="shortfall",false
            readBags()
        else
            sortBy,descending=prevSort or "total",prevDesc or false
        end
        scroll:SetVerticalScroll(0)
        render()
    end)
    scan=button(content,T("Обновить цены","Refresh prices"),139,481,-7,function() start() end)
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
    status=front(content,"",562,15,-39)
    searchBox=CreateFrame("EditBox",nil,content,"InputBoxTemplate")
    searchBox:SetSize(180,20)
    searchBox:SetPoint("TOPLEFT",590,-40)
    searchBox:SetAutoFocus(false)
    searchBox:SetMaxLetters(60)
    local placeholder=front(searchBox,T("Поиск","Search"),165,0,-3,"GameFontDisable")
    searchBox:SetScript("OnTextChanged",function(self)
        query=self:GetText() or ""
        if query=="" then placeholder:Show() else placeholder:Hide() end
        if scroll and not M.searchPending then
            M.searchPending=true
            C_Timer.After(.05,function()
                M.searchPending=false
                if pane and pane:IsVisible() then scroll:SetVerticalScroll(0); render() end
            end)
        end
    end)
    searchBox:SetScript("OnEscapePressed",function(self) self:SetText(""); self:ClearFocus() end)
    searchBox:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    status:SetWidth(560)
    local specs={{"name",T("Название","Name"),211,10},
        {false,T("Ур.","Lvl"),32,221},{"goods",T("Дешёвый набор","Cheapest fill"),198,253},
        {"shortfall",T("Докупить","To buy"),98,451},
        {"fill",T("Набор","Fill"),100,549},{"total",T("Итого","Total"),105,649}}
    for _,h in ipairs(specs) do
        local id,label,width,x=unpack(h)
        local b=CreateFrame("Button",nil,content,"ColumnDisplayButtonShortTemplate")
        b:SetPoint("TOPLEFT",x,-66)
        b:SetSize(width,19)
        b:SetText(label)
        if id=="goods" then itemHeader=b end
        if id and id~="goods" then
            b.label=label
            headers[id]=b
            b:SetScript("OnClick",function()
                if sortBy==id or (sortBy=="rep" and id=="fill") then descending=not descending
                else sortBy,descending=id,false end
                scroll:SetVerticalScroll(0)
                render()
            end)
        else b:EnableMouse(false) end
    end
    scroll=CreateFrame("ScrollFrame","ForeverCrateCostsScroll",content,"UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT",10,-86)
    scroll:SetPoint("BOTTOMRIGHT",-31,30)
    inner=CreateFrame("Frame",nil,scroll)
    inner:SetSize(747,1)
    scroll:SetScrollChild(inner)
    scroll:HookScript("OnVerticalScroll",function(_,offset) drawRows(offset) end)
    footer=front(content,T("Наведи курсор на ящик, чтобы увидеть цены всех наборов.  * Данные неполные.",
        "Hover over a crate for bundle prices.  * Incomplete data."),216,0,0)
    footer:ClearAllPoints()
    footer:SetPoint("BOTTOMLEFT",content,"BOTTOMLEFT",15,7)
    local function bottom(label,width,x,fn)
        local b=button(content,label,width,x,0,fn)
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT",content,"BOTTOMLEFT",x,4)
        return b
    end
    planButton=bottom(T("Список покупок","Shopping list"),135,231,function()
        planPage=1; planPanel:SetShown(not planPanel:IsShown()); render()
    end)
    readyButton=bottom(T("Можно сдать","Ready"),116,367,function()
        readyOnly=not readyOnly; scroll:SetVerticalScroll(0); render()
    end)
    repButton=bottom(T("За 100 реп.","Per 100 rep"),110,484,function()
        sortBy=sortBy=="rep" and "total" or "rep"; descending=false; scroll:SetVerticalScroll(0); render()
    end)
    retryButton=bottom("",139,596,function() if doneAt then start(doneAt.failed) end end)
    planPanel=CreateFrame("Frame",nil,content,"InsetFrameTemplate")
    planPanel:SetPoint("TOPLEFT",6,-64); planPanel:SetPoint("BOTTOMRIGHT",-6,26)
    planPanel:SetFrameLevel(scroll:GetFrameLevel()+8); planPanel:EnableMouse(true)
    local bg=planPanel:CreateTexture(nil,"BACKGROUND")
    bg:SetAllPoints(); bg:SetColorTexture(.12,.115,.10,1)
    front(planPanel,T("Сдачи и покупки","Turn-ins and shopping"),260,14,-7)
    front(planPanel,T("Нажмите на предмет, чтобы найти его на аукционе.","Click an item to search the auction house."),445,280,-7,"GameFontHighlightSmall")
    planHint=front(planPanel,"",650,14,-39,"GameFontHighlight")
    planRows={}
    for i=1,pageSize do
        local w=CreateFrame("Button",nil,planPanel)
        planRows[i]=w
        w:SetSize(730,23); w:SetPoint("TOPLEFT",12,-30-(i-1)*25)
        w.label=front(w,"",292,0,-4,"GameFontHighlightSmall")
        w.detail=front(w,"",348,298,-4,"GameFontHighlightSmall")
        w:SetScript("OnClick",function() auctionSearch(w.item) end)
        w.minus=button(w,"−",29,651,0,function()
            local pick=selection[w.entry.id]
            pick.count=pick.count-1
            if pick.count==0 then selection[w.entry.id]=nil end
            render()
        end)
        w.plus=button(w,"+",29,685,0,function() selection[w.entry.id].count=selection[w.entry.id].count+1; render() end)
    end
    planPrev=button(planPanel,"<",30,12,-235,function() planPage=planPage-1; drawPlan() end)
    planPageText=front(planPanel,"",68,50,-239)
    planNext=button(planPanel,">",30,121,-235,function() planPage=planPage+1; drawPlan() end)
    planPage=1
    planPanel:Hide()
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
        if not selection then
            selection=M.restoreShopping(ForeverCrateCostsShopping)
            ForeverCrateCostsShopping=selection
        end
        M.refreshQuestFlags()
        local settings=M.storage().settings
        sortBy=({name=true,fill=true,total=true,shortfall=true,rep=quests()})[settings.sort] and settings.sort or sortBy
        descending=settings.desc==true
        bagsOnly=settings.bags==true and not not bagAPI()
        readyOnly=settings.ready==true and not not bagAPI()
        levelOnly=settings.level==true
        characterLevel=UnitLevel("player") or 0
        expanded=type(settings.expanded)=="table" and settings.expanded or expanded
        openHistory()
        if not content then buildPane() end
        if M.auctionator.available() then
            if mode=="cache" or not doneAt then readCache() end
            if not doneAt and cacheCount>0 then mode="cache" end
        elseif mode=="cache" then mode="live" end
        readBags()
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
        local index
        for i,button in ipairs(root.Tabs) do if button==tab then index=i; break end end
        if not index then index=#root.Tabs+1; root.Tabs[index]=tab end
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
local function diagnosticReport()
    local get=C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    local build=GetBuildInfo and {GetBuildInfo()} or {}
    local ids,totalBags=0,0
    for _,n in pairs(bags) do ids=ids+1;totalBags=totalBags+n end
    local memAPI=C_AddOns or {}
    local update=memAPI.UpdateAddOnMemoryUsage or UpdateAddOnMemoryUsage
    local memory=memAPI.GetAddOnMemoryUsage or GetAddOnMemoryUsage
    if update then update() end
    local a=M.auctionator
    local report={addon=get and get("ForeverCrateCosts","Version"),client=build[1],build=build[2],
        auctionator=get and get("Auctionator","Version"),api=not not a.available(),dbEvent=a.public==true,
        scanEvent=a.listener~=nil,bagAPI=not not bagAPI(),tab=tab~=nil,visible=pane and pane:IsVisible() or false,
        cached=cacheCount,requested=cacheTotal,bagItems=ids,bagUnits=totalBags,history=#visits,
        memoryKiB=memory and memory("ForeverCrateCosts"),priceReads=a.reads,updates=a.updates,
        scanCPUms=a.captureMs,scanMaxBatchMs=a.maxBatchMs,completed=a.completed or 0,
        errors=a.errors,scanItem=job and job.ids[job.i],scanPhase=job and job.phase,
        lastMiss=job and job.lastMiss or doneAt and doneAt.lastMiss,warning=M.storageWarning or (doneAt and doneAt.issue),timings=diagnostics,
        sample={},bags={},source=mode}
    for _,id in ipairs({2447,12359,8069}) do
        local reading=data()[id]
        if reading then report.sample[id]={copper=M.quote(reading,1),age=reading.age,state=reading.state or "targeted"} end
        report.bags[id]=bags[id]
    end
    M.storage().diagnostic=report
    return report
end
SlashCmdList.FOREVERCRATECOSTS=function(args)
    if args=="diag" or args=="diag off" then
        diagnostics.enabled=args=="diag"
        M.auctionator.profile=diagnostics.enabled
        local r=diagnosticReport()
        print("FCC · "..(r.addon or "?").." · "..r.cached.."/"..r.requested.." · "..r.history..T(" снимков. Отчёт: ForeverCrateCostsDB.diagnostic"," scans. Report: ForeverCrateCostsDB.diagnostic"))
        return
    end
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
    PLAYER_LEVEL_UP=true, QUEST_LOG_UPDATE=true, QUEST_TURNED_IN=true, ADDON_LOADED=true, PLAYER_LOGIN=true, BANKFRAME_OPENED=true, BANKFRAME_CLOSED=true, AUCTION_HOUSE_SHOW=true, AUCTION_HOUSE_CLOSED=true, PLAYER_LOGOUT=true, BAG_UPDATE_DELAYED=true,
    COMMODITY_SEARCH_RESULTS_ADDED="commodity", COMMODITY_SEARCH_RESULTS_UPDATED="commodity",
    ITEM_SEARCH_RESULTS_ADDED="item", ITEM_SEARCH_RESULTS_UPDATED="item",
}
local function updated()
    cacheDirty=true
    if pane and pane:IsVisible() and mode=="cache" and not M.refreshPending then
        M.refreshPending=true
        C_Timer.After(0,function()
            M.refreshPending=false
            if pane and pane:IsVisible() and mode=="cache" then readCache(); openHistory(); render() end
        end)
    end
end
for ev in pairs(events) do frame:RegisterEvent(ev) end
frame:SetScript("OnEvent",function(_,ev,key)
    if ev=="ADDON_LOADED" or ev=="PLAYER_LOGIN" then
        if ev=="PLAYER_LOGIN" or key=="Auctionator" or key=="ForeverCrateCosts" then M.auctionator.attach(updated) end
    elseif ev=="PLAYER_LEVEL_UP" then
        characterLevel=key
        render()
    elseif ev=="QUEST_LOG_UPDATE" or ev=="QUEST_TURNED_IN" then
        M.refreshQuestFlags(ev=="QUEST_TURNED_IN" and key)
        if pane and pane:IsVisible() and not M.questRefreshPending then
            M.questRefreshPending=true
            C_Timer.After(0,function()
                M.questRefreshPending=false
                render()
            end)
        end
    elseif ev=="AUCTION_HOUSE_SHOW" then M.auctionator.houseKey=M.marketKey(); M.auctionator.attach(updated); C_Timer.After(0,make)
    elseif ev=="BANKFRAME_OPENED" or ev=="BANKFRAME_CLOSED" then
        M.bankOpen=ev=="BANKFRAME_OPENED"
        M.readBank()
    elseif ev=="AUCTION_HOUSE_CLOSED" or ev=="PLAYER_LOGOUT" then
        if diagnostics.enabled and ev=="PLAYER_LOGOUT" then diagnosticReport() end
        M.auctionator.houseKey=nil
        closeHistory()
        if job then stop() end
        books,doneAt,snapshots={},nil,{}
        cacheDirty=true
    elseif ev=="BAG_UPDATE_DELAYED" then
        if M.bankOpen then M.readBank() end
        if pane and pane:IsVisible() then readBags(); render() end
    else receive(events[ev],key) end
end)
