-- Zartock Chat Links
--
-- Turns web addresses in chat messages into clickable links. Clicking one
-- opens a small box with the address already selected, so Ctrl+C copies it.
-- Shift-clicking puts the address into the chat input instead.
--
-- Addons cannot open a web browser or write to the clipboard themselves
-- (both are reserved for Blizzard's own code), so copying through a selected
-- edit box is as far as an addon can go.
--
-- Links use the "addon:" hyperlink type, which the default UI passes on to
-- SetItemRef without trying to show a tooltip for it.

local ADDON_NAME, ns = ...

local LINK_PREFIX = "addon:" .. ADDON_NAME .. ":";

local DEFAULTS = {
    enabled = true,
    autoClose = true,     -- close the copy box after Ctrl+C
    color = "4da6ff",     -- link colour as RRGGBB
};

-- Bare addresses without "http://" or "www." only count as links when they
-- end in one of these, so that "lol.wtf" or "v1.2" stay plain text.
local KNOWN_TLDS = {};
for tld in ([[
    com net org edu gov io gg tv me co uk de fr eu nl be se no dk fi pl it es
    pt ru us ca au nz info biz app dev xyz gl ly to fm ws cc link site online
]]):gmatch("%a+") do
    KNOWN_TLDS[tld] = true;
end

local CHAT_EVENTS = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE",
    "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM",
    "CHAT_MSG_BN_INLINE_TOAST_BROADCAST",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
    "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_GUILD_ACHIEVEMENT",
    "CHAT_MSG_CHANNEL", "CHAT_MSG_COMMUNITIES_CHANNEL",
    "CHAT_MSG_AFK", "CHAT_MSG_DND", "CHAT_MSG_SYSTEM",
};

local db;

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff4da6ffZartock Chat Links:|r " .. msg);
end

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value);
end

--------------------------------------------------------------------------------
-- Finding addresses
--------------------------------------------------------------------------------

local function LooksLikeUrl(word)
    -- scheme://host...
    if word:find("^%a[%w+.-]*://[%w%[]") then
        return true;
    end

    if word:find("^[Ww][Ww][Ww]%.[%w-]+%.%w") then
        return true;
    end

    -- Bare host, optionally followed by :port, /path, ?query or #fragment.
    local host = word:match("^([^/:?#]+)");
    if not host then
        return false;
    end

    -- IPv4 address, e.g. a voice server.
    if host:find("^%d+%.%d+%.%d+%.%d+$") then
        return true;
    end

    if not host:find("^[%w-]+%.[%w.-]+$") then
        return false;
    end

    local tld = host:match("%.(%a+)$");
    return tld ~= nil and KNOWN_TLDS[tld:lower()] == true;
end

local function MakeLink(url)
    return "|cff" .. db.color .. "|H" .. LINK_PREFIX .. url .. "|h" .. url .. "|h|r";
end

-- Wraps every address in plain text (no escape sequences) in a link.
local function LinkifyPlain(text)
    return (text:gsub("%S+", function(word)
        -- Keep brackets and punctuation around the address out of the link.
        local lead, core, trail = word:match("^([%(%[<\"']*)(.-)([%.,;:!%?%)%]>\"']*)$");
        if core == "" then
            return nil;
        end

        -- A closing bracket that matches one inside the address belongs to
        -- it, as in wiki links like ".../Foo_(bar)".
        if trail:sub(1, 1) == ")" and core:find("%(") and not core:find("%)") then
            core, trail = core .. ")", trail:sub(2);
        end

        if not LooksLikeUrl(core) then
            return nil;
        end

        return lead .. MakeLink(core) .. trail;
    end));
end

-- The end of the escape sequence that starts at text[i] (which is "|").
local function EscapeEnd(text, i)
    local kind = text:sub(i + 1, i + 1);

    local closers = { H = "|h.-|h", T = "|t", A = "|a", K = "|k" };
    if closers[kind] then
        local _, last = text:find(closers[kind], i + 2);
        return last or #text;
    end

    if kind == "c" then
        return i + 9; -- |cAARRGGBB
    end

    return i + 1; -- |r, |n, || and so on
end

-- Links addresses in a chat message, leaving existing links (items, players,
-- quests...), textures and colour codes alone.
local function Linkify(text)
    if not text:find("[%./]") then
        return text;
    end

    local parts = {};
    local pos = 1;

    while pos <= #text do
        local bar = text:find("|", pos, true);
        if not bar then
            parts[#parts + 1] = LinkifyPlain(text:sub(pos));
            break;
        end

        if bar > pos then
            parts[#parts + 1] = LinkifyPlain(text:sub(pos, bar - 1));
        end

        local last = EscapeEnd(text, bar);
        parts[#parts + 1] = text:sub(bar, last);
        pos = last + 1;
    end

    return table.concat(parts);
end

local function ChatFilter(_, _, msg, ...)
    if not db or not db.enabled or type(msg) ~= "string" or IsSecret(msg) then
        return false;
    end

    local ok, linked = pcall(Linkify, msg);
    if ok and linked ~= msg then
        return false, linked, ...;
    end

    return false;
end

-- The guild message of the day is not a CHAT_MSG_ event: the chat frame
-- formats it with GUILD_MOTD_TEMPLATE and prints it straight away, so the
-- message filters above never see it. Instead each chat frame's AddMessage
-- is wrapped, and only lines that match the template are changed.
local function MotdPattern()
    if type(GUILD_MOTD_TEMPLATE) ~= "string" or not GUILD_MOTD_TEMPLATE:find("%s", 1, true) then
        return nil;
    end

    local escaped = GUILD_MOTD_TEMPLATE:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0");
    return "^" .. escaped:gsub("%%%%s", "(.*)", 1) .. "$";
end

local function HookGuildMotd()
    local pattern = MotdPattern();
    if not pattern then
        return;
    end

    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local chatFrame = _G["ChatFrame" .. i];
        if chatFrame and chatFrame.AddMessage then
            local original = chatFrame.AddMessage;
            chatFrame.AddMessage = function(self, text, ...)
                if db.enabled and type(text) == "string" and not IsSecret(text) then
                    local ok, isMotd = pcall(string.find, text, pattern);
                    if ok and isMotd then
                        local linkedOk, linked = pcall(Linkify, text);
                        if linkedOk then
                            text = linked;
                        end
                    end
                end
                return original(self, text, ...);
            end;
        end
    end
end

--------------------------------------------------------------------------------
-- Copy box
--------------------------------------------------------------------------------

local popup;

local function CreatePopup()
    local frame = CreateFrame("Frame", "ZartockChatLinksPopup", UIParent, "BackdropTemplate");
    frame:SetSize(460, 96);
    frame:SetPoint("CENTER", 0, 180);
    frame:SetFrameStrata("DIALOG");
    frame:SetToplevel(true);
    frame:SetClampedToScreen(true);
    frame:SetMovable(true);
    frame:EnableMouse(true);
    frame:RegisterForDrag("LeftButton");
    frame:SetScript("OnDragStart", frame.StartMoving);
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing);
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    });
    frame:Hide();
    tinsert(UISpecialFrames, frame:GetName()); -- Esc closes it

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal");
    title:SetPoint("TOP", 0, -18);
    title:SetText("Copy link");

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton");
    close:SetPoint("TOPRIGHT", -6, -6);

    local editBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate");
    editBox:SetPoint("TOPLEFT", 26, -40);
    editBox:SetPoint("TOPRIGHT", -24, -40);
    editBox:SetHeight(20);
    editBox:SetAutoFocus(false);
    editBox:SetMaxLetters(0);
    frame.editBox = editBox;

    local hint = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall");
    hint:SetPoint("BOTTOM", 0, 18);
    frame.hint = hint;

    local function SelectAll()
        editBox:SetFocus();
        editBox:HighlightText();
        editBox:SetCursorPosition(#editBox:GetText());
    end

    -- Read-only: any typing puts the address back.
    editBox:SetScript("OnTextChanged", function(self, userInput)
        if userInput and self:GetText() ~= frame.url then
            self:SetText(frame.url);
            SelectAll();
        end
    end);
    editBox:SetScript("OnEditFocusGained", function(self)
        self:HighlightText();
    end);
    editBox:SetScript("OnMouseUp", SelectAll);
    editBox:SetScript("OnEscapePressed", function()
        frame:Hide();
    end);
    editBox:SetScript("OnEnterPressed", function()
        frame:Hide();
    end);
    editBox:SetScript("OnKeyDown", function(_, key)
        local copyKey = IsControlKeyDown() or (IsMetaKeyDown and IsMetaKeyDown());
        if db.autoClose and copyKey and key == "C" then
            -- Let the edit box finish copying first.
            C_Timer.After(0.05, function()
                frame:Hide();
                Print("Link copied.");
            end);
        end
    end);

    frame:SetScript("OnShow", SelectAll);
    frame:SetScript("OnHide", function()
        editBox:ClearFocus();
    end);

    frame.SelectAll = SelectAll;
    return frame;
end

local function ShowCopyBox(url)
    popup = popup or CreatePopup();
    popup.url = url;
    popup.editBox:SetText(url);
    popup.hint:SetText(db.autoClose
        and "Press Ctrl+C to copy (closes automatically). Esc to cancel."
        or "Press Ctrl+C to copy, then Esc or Enter to close.");

    if popup:IsShown() then
        popup.SelectAll();
    else
        popup:Show();
    end
end

local function InsertIntoChat(url)
    if ChatEdit_InsertLink and ChatEdit_InsertLink(url) then
        return;
    end

    -- No chat input open yet: open one with the address in it.
    if ChatFrame_OpenChat then
        ChatFrame_OpenChat(url);
    end
end

hooksecurefunc("SetItemRef", function(link)
    if type(link) ~= "string" or IsSecret(link) then
        return;
    end

    local url = link:match("^" .. LINK_PREFIX:gsub("%p", "%%%0") .. "(.+)$");
    if not url then
        return;
    end

    if IsModifiedClick("CHATLINK") then
        InsertIntoChat(url);
    else
        ShowCopyBox(url);
    end
end);

--------------------------------------------------------------------------------
-- Setup and slash command
--------------------------------------------------------------------------------

local AddMessageEventFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
    or ChatFrame_AddMessageEventFilter;

local loader = CreateFrame("Frame");
loader:RegisterEvent("ADDON_LOADED");
loader:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON_NAME then
        return;
    end
    self:UnregisterEvent("ADDON_LOADED");

    ZartockChatLinksDB = ZartockChatLinksDB or {};
    db = ZartockChatLinksDB;
    for key, value in pairs(DEFAULTS) do
        if db[key] == nil then
            db[key] = value;
        end
    end

    for _, event in ipairs(CHAT_EVENTS) do
        AddMessageEventFilter(event, ChatFilter);
    end

    HookGuildMotd();
end);

local function OnOff(value)
    return value and "|cff00ff00on|r" or "|cffff5555off|r";
end

SLASH_ZARTOCKCHATLINKS1 = "/zcl";
SLASH_ZARTOCKCHATLINKS2 = "/zartockchatlinks";
SlashCmdList["ZARTOCKCHATLINKS"] = function(msg)
    local cmd, arg = strtrim(msg or ""):lower():match("^(%S*)%s*(.-)$");

    if cmd == "on" or cmd == "off" then
        db.enabled = cmd == "on";
        Print("Links in chat " .. OnOff(db.enabled) .. ". Only new messages are affected.");
    elseif cmd == "autoclose" then
        db.autoClose = not db.autoClose;
        Print("Close the copy box after Ctrl+C: " .. OnOff(db.autoClose));
    elseif cmd == "color" and arg:find("^%x%x%x%x%x%x$") then
        db.color = arg;
        Print("Link colour set to |cff" .. arg .. arg .. "|r. Only new messages are affected.");
    elseif cmd == "test" then
        local samples = {
            "Logs are up: https://www.warcraftlogs.com/reports/abc123#fight=last",
            "Join the voice server at 192.168.1.20:9987 or see example.com/info.",
        };
        for _, sample in ipairs(samples) do
            DEFAULT_CHAT_FRAME:AddMessage("[Test] " .. Linkify(sample));
        end
        -- Printed unchanged, so the guild message of the day hook has to link it.
        if GUILD_MOTD_TEMPLATE then
            DEFAULT_CHAT_FRAME:AddMessage(format(GUILD_MOTD_TEMPLATE, "Raid signups at raid-helper.dev/events"));
        end
    elseif cmd == "copy" and arg ~= "" then
        ShowCopyBox(strtrim(msg):match("^%S+%s+(.+)$"));
    else
        Print("Click a link in chat to copy it, Shift-click to put it in the chat input.");
        Print("/zcl on | off - turn link detection " .. (db.enabled and "off" or "on") .. " (now " .. OnOff(db.enabled) .. ")");
        Print("/zcl autoclose - close the copy box after Ctrl+C (now " .. OnOff(db.autoClose) .. ")");
        Print("/zcl color RRGGBB - link colour (now |cff" .. db.color .. db.color .. "|r)");
        Print("/zcl copy <text> - open the copy box with any text");
        Print("/zcl test - print some sample links");
    end
end;
