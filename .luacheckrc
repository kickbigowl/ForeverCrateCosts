std = "lua51"
-- Report unknown globals. The UI predates this development branch and has separate style.
only = {"11.", "12."}
globals = {"ForeverCrateCostsShopping","ForeverCrateCostsHistory","ForeverCrateCostsDB","SLASH_FOREVERCRATECOSTS1","SlashCmdList","AuctionHouseFrameDisplayMode","AuctionHouseFrame"}
read_globals = {"C_QuestLog","IsQuestFlaggedCompleted","C_AddOns","C_AuctionHouse","C_Container","C_CurrencyInfo","C_Item","C_Map","C_Timer","Auctionator","CreateFrame","Enum","GameTooltip","GetAddOnMetadata","GetAddOnMemoryUsage","GetBuildInfo","GetCoinTextureString","GetCurrentRegionName","GetLocale","GetRealmID","GetServerTime","GetTime","LibStub","NUM_BAG_SLOTS","PanelTemplates_SetNumTabs","PanelTemplates_TabResize","PanelTemplates_UpdateTabs","UnitFactionGroup","UnitLevel","UpdateAddOnMemoryUsage","date","debugprofilestop","hooksecurefunc"}
