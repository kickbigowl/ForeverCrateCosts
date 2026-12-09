-- Exercise the distributed database methods directly for multiple scans on one day.
local root=assert(arg[1])
local now=86400*2500
time=function() return now end
LibStub=function() return {} end
CreateFromMixins=function(...) local r={};for i=1,select("#",...) do for k,v in pairs(select(i,...)) do r[k]=v end end;return r end
Auctionator={Constants={SCAN_DAY_0=0},Config={Options={PRICE_HISTORY_DAYS="days"},Get=function() return 21 end},
  Utilities={TableKeys=function(t) local r={};for k in pairs(t) do r[#r+1]=k end;return r end}}
Auctionator.DatabaseMixin={}
dofile(root.."/Source/Database/Mixin.lua")
local db=setmetatable({},{__index=Auctionator.DatabaseMixin})
db:Init({})
db:SetPrice("2447",40,3)
db:SetPrice("2447",65,2)
db:SetPrice("2447",50,8)
local r=db.db["2447"]
assert(r.m==50 and r.h["2500"]==65 and r.l["2500"]==50 and r.a["2500"]==8)
now=now+86400
assert(db:GetPriceAge("2447")==1 and db:GetPrice("2447")==50)
db:SetPrice("2447",45,2)
print("359 day rollover",r.h["2501"],r.l["2501"],r.h["2500"],r.l["2500"],db:GetPriceAge("2447"))
-- Recreate an addon session on the new day and check its first observation.
dofile(root.."/Source/Database/Mixin.lua")
db=setmetatable({},{__index=Auctionator.DatabaseMixin})
db:Init({})
db:SetPrice("2447",45,2)
assert(db:GetPrice("2447")==45 and db:GetPriceAge("2447")==0)
local dayKey=next(db.db["2447"].h)
assert(tonumber(dayKey)==2501)
print("PASS: actual 359 Mixin aggregates same-day updates and reports age in scan days")
