-- Luacheck settings: Lua 5.1 as the game runs it, plus the game's globals the add-on reads.
std = "lua51"
max_line_length = false
exclude_files = { "dist/" }
-- Unused arguments are reported, except a callback's fixed ones: self, event, and any name starting with _ (write
-- _elapsed, _button when a handler's signature forces an argument you don't use).
ignore = { "212/self", "212/event", "21./_.*" }

globals = { "CraftingAndFarmingForeverDB", "SLASH_CFF1", "SLASH_CFF2" }

read_globals = {
	"ATTACHMENTS_MAX_SEND", "ClearSendMail", "ClickSendMailItemButton", "GetSendMailItem", "GetSendMailPrice", "MailFrame",
	"MailFrameTab_OnClick", "SendMail", "SendMailFrame", "RegionalUniqueNamesEnabled", "Constants",
	"BuyMerchantItem", "C_MerchantFrame", "ERR_BAG_FULL", "ERR_INV_FULL", "ERR_NOT_ENOUGH_MONEY", "GetMerchantItemID",
	"GetMerchantItemInfo", "GetMerchantItemLink", "GetMerchantItemMaxStack", "GetMerchantNumItems", "GetProfessions", "GetProfessionInfo", "MerchantFrame",
	"ATTACHMENTS_MAX_RECEIVE", "AUCTION_EXPIRED_MAIL_SUBJECT", "AUCTION_REMOVED_MAIL_SUBJECT",
	"AUCTION_SOLD_MAIL_SUBJECT", "AuctionHouseFrame", "Auctionator", "CANCEL", "C_AddOns", "C_AuctionHouse",
	"C_Container", "C_Item", "C_Map", "C_QuestLog", "C_Spell", "C_Timer", "C_Traits", "C_EventUtils", "C_TradeSkillUI", "ChatEdit_GetLastTellTarget",
	"ChatFrame1", "ClearCursor", "ChatFrameUtil", "ChatFrame_OpenChat", "CreateColor", "CreateFrame", "Enum", "GameTooltip",
	"GameTooltip_Hide", "GetBuildInfo", "GetPhysicalScreenSize", "GetLocale", "SecondsToTime", "GetCVarBool", "GetCVar", "SetCVar", "PlaySound", "SOUNDKIT", "GetCurrentKeyBoardFocus", "GetCursorInfo", "GetChannelList", "GetCursorPosition", "GetInboxHeaderInfo",
	"GetInboxInvoiceInfo", "GetInventoryItemID", "GetInboxItem", "GetInboxNumItems", "TakeInboxItem", "GetMoney", "GetRealmName", "GetSpellInfo", "GetSpellBaseCooldown",
	"GetSpellTexture", "GetTime", "HideUIPanel", "InCombatLockdown", "IsControlKeyDown", "IsInGuild", "IsInInstance",
	"InterfaceOptions_AddCategory", "IsShiftKeyDown", "ItemLocation", "ItemRefTooltip", "TooltipDataProcessor", "LibStub", "Minimap", "NO", "ProfessionsFrame", "Settings", "SettingsPanel", "StaticPopup_Hide",
	"StaticPopup_Show", "TRADE", "UIParent", "GetShapeshiftForm", "SecureCmdOptionParse", "GetNumShapeshiftForms", "GetShapeshiftFormInfo", "C_UnitAuras", "IsMounted", "UnitCastingInfo", "UnitClass", "UnitGUID", "UnitName", "YES",
	"C_CurrencyInfo", "C_Reputation", "C_TooltipInfo", "ChatEdit_InsertLink", "EJ_GetInstanceInfo", "GetFactionInfoByID",
	"IsModifiedClick", "UnitFactionGroup",
	"date", "geterrorhandler", "hooksecurefunc", "issecretvalue", "time", "wipe",
	-- Tables the add-on adds entries to.
	SlashCmdList = { other_fields = true, read_only = false },
	StaticPopupDialogs = { other_fields = true, read_only = false },
	UISpecialFrames = { other_fields = true, read_only = false },
}

-- Generated data.
files["Sources.lua"] = { ignore = { "631" } }
files["RecipeSources.lua"] = { ignore = { "631" } }
files["Stations.lua"] = { ignore = { "631" } }
-- The tests stand in for the game, so they define its globals.
files["tests/"] = { std = "lua51", ignore = { "111", "112", "113", "121", "122", "131", "142", "143", "4.." } }
