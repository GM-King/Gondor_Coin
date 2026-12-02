local objects, named = {}, {}
local methods = {}
local meta = {__index=function(_,key) return methods[key] or function() end end}
local function widget(name,parent)
    local object=setmetatable({name=name,parent=parent,scripts={},width=0,height=0,visible=true,
        text="", x=0, y=0, fields={}},meta)
    objects[#objects+1]=object
    if name then named[name]=object end
    return object
end
function methods:SetScript(name,fn) self.scripts[name]=fn end
function methods:SetText(text) self.text=text end
function methods:GetText() return self.text end
function methods:SetSize(w,h)
    self.width,self.height=w,h
    if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self) end
end
function methods:SetWidth(w) self.width=w end
function methods:GetSize() return self.width,self.height end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:GetName() return self.name end
function methods:GetCenter() return self.x,self.y end
function methods:GetFrameLevel() return 1 end
function methods:SetResizeBounds(...) self.fields.bounds={...} end
function methods:StartSizing(corner) self.fields.corner=corner end
function methods:SetShown(visible) self.visible=visible end
function methods:IsShown() return self.visible end
function methods:Show() self.visible=true end
function methods:Hide() self.visible=false end
function methods:CreateTexture() return widget(nil,self) end
function methods:CreateFontString() return widget(nil,self) end
function methods:GetHighlightTexture() return widget(nil,self) end
function methods:CreateLine() return widget(nil,self) end
function methods:SetTextColor(...) self.fields.color={...} end
function methods:SetTexture(path) self.fields.texture=path end
function methods:SetNormalTexture(path) self.fields.normal=path end
CreateFrame=function(_,name,parent) return widget(name,parent) end
UIParent,Minimap,GameTooltip=widget(),widget(),widget()
UIParent:SetSize(1280,800)
UISpecialFrames={}
tinsert=table.insert
date=os.date
local now=GetServerTime()
local E={active=true,portfolio={trades={}},market={history={},latest={},valuations={}},baskets={}}
assert(loadfile(addonPath.."/Model.lua"))("Gondor_Coin_Exchange",E)
assert(loadfile(addonPath.."/UI.lua"))("Gondor_Coin_Exchange",E)
E.name=tostring
E.auctionator=function() end
E.requestHistory=function() end
E.journalStatus=function() return "Backups enabled." end
E.earned=function() return 100 end
E.valuation=function() return 1000000 end
E.portfolio.trades={{id=2770,qty=1,price=10000},{id=12363,qty=-1,price=10000,action="short"}}
E.market.valuations={[2770]={price=15000,at=now},[12363]={price=15000,at=now}}
local function byText(value)
    for _,item in ipairs(objects) do if item.text==value then return item end end
end
E.showMinimap(true)
local icon=named.GondorCoinMinimapButton
icon.scripts.OnMouseDown()
icon.scripts.OnDragStart(icon)
icon.x,icon.y=20,30
icon.scripts.OnDragStop(icon)
icon.scripts.OnClick()
assert(E.portfolio.minimap.x==20 and not named.GondorCoinExchangeFrame)
icon.scripts.OnMouseDown()
icon.scripts.OnClick()
local frame=named.GondorCoinExchangeFrame
assert(frame:IsShown())
local sort=assert(byText("Name A to Z"))
sort.scripts.OnClick()
assert(sort.text=="Price low to high")
sort.scripts.OnClick()
assert(sort.text=="Price high to low")
local pin
for _,item in ipairs(objects) do if type(rawget(item,"mark"))=="table" and rawget(item.parent,"data") then pin=item; break end end
assert(pin)
local pinnedID=pin.parent.data.id
pin.scripts.OnClick()
assert(E.portfolio.pins[pinnedID])
assert(byText("Portfolio")).scripts.OnClick()
assert(byText("+0.5 $GC").fields.color[2] > byText("+0.5 $GC").fields.color[1])
assert(byText("-0.5 $GC").fields.color[1] > byText("-0.5 $GC").fields.color[2])
for _,item in ipairs(objects) do
    if item.fields.normal and item.fields.normal:find("SizeGrabber",1,true) then
        item.scripts.OnMouseDown(item,"LeftButton")
        assert(frame.fields.corner=="BOTTOMRIGHT")
        frame:SetSize(1100,650)
        item.scripts.OnMouseUp()
    end
end
assert(E.portfolio.window.width==1100 and E.portfolio.window.height==650)
icon.scripts.OnClick()
assert(not frame:IsShown())
E.showMinimap(false)
assert(not icon:IsShown())
