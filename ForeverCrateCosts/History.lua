local _, M = ...
M.historyLimit = 10

-- A catalogue item may be needed in several distinct quantities. Quote all of
-- them while the book is available, then release the underlying auction rows.
local quantities = {}
local function addQuantity(id, amount)
    quantities[id] = quantities[id] or {}
    quantities[id][amount] = true
end
for _, catalogue in ipairs({M.crates, M.quests}) do
    for _, entry in ipairs(catalogue) do
        if not entry.bound then addQuantity(entry[1], 1) end
        for _, option in ipairs(entry[5]) do addQuantity(option[1], option[2]) end
    end
end

function M.compactBook(id, book)
    for amount in pairs(quantities[id]) do M.quote(book, amount) end
    book.lots = nil
    return book
end

-- One completed visit per slot. Negative stock observations are represented by
-- false at the exact requested quantity. Missing keys mean "not measured".
function M.closeVisit(visits, items, timestamp)
    if not next(items) then return end
    if #visits >= M.historyLimit then table.remove(visits, 1) end
    visits[#visits+1] = {time=timestamp, items=items}
end

local function itemCost(items, id, amount)
    local quotes = items[id]
    if quotes then return quotes[amount] end
end
M.historyItemCost = itemCost

function M.historyRowCost(items, entry, owned, option)
    if entry.bound then return end
    local box = owned and 0 or itemCost(items, entry[1], 1)
    if not box then return end
    if option then
        local cost = itemCost(items, option[1], option[2])
        if cost then return box + cost end
        return
    end
    local best
    for _, candidate in ipairs(entry[5]) do
        local cost = itemCost(items, candidate[1], candidate[2])
        -- A missing alternative could undercut the others. A checked but
        -- unavailable alternative (false) cannot.
        if cost == nil then return end
        if cost and (not best or cost < best) then best = cost end
    end
    if best then return box + best end
end

function M.historyMean(visits, readCost, ...)
    local total, count = 0, 0
    for _, visit in ipairs(visits) do
        local price = readCost(visit.items, ...)
        if price and price > 0 then
            total, count = total + price, count + 1
        end
    end
    if count > 0 then return total / count, count end
    return nil, 0
end
