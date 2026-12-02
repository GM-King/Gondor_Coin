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
function methods:SetPoint(...) self.fields.point={...} end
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
local assetNames={[2770]="A Ore",[12363]="B Crystal",[333]="C Cloth",[444]="D Herb"}
E.name=function(id) return assetNames[id] or tostring(id) end
E.auctionator=function() end
E.requestHistory=function() end
E.journalStatus=function() return "Backups enabled." end
E.earned=function() return 100 end
E.valuation=function() return 1000000 end
E.portfolio.trades={{id=2770,qty=1,price=10000},{id=12363,qty=-1,price=10000,action="short"},
    {id=333,qty=3,price=5000},{id=444,qty=1,price=10000}}
E.market.valuations={[2770]={price=15000,at=now},[12363]={price=15000,at=now},[333]={price=6000,at=now}}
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
local function rowOrder()
    local order={}
    for _,item in ipairs(objects) do
        local row=rawget(item,"data")
        if row and row.side and item:IsShown() then order[#order+1]=row.text:sub(1,1) end
    end
    return table.concat(order)
end
local function verifySort(title,first,second)
    local header=assert(byText(title)).parent
    header.scripts.OnClick()
    assert(rowOrder()==first,title.." first direction: "..rowOrder())
    header.scripts.OnClick()
    assert(rowOrder()==second,title.." second direction: "..rowOrder())
end
assert(rowOrder()=="ABCD")
assert(not byText("Portfolio  ·  100 $GC"))
verifySort("Asset","DCBA","ABCD")
verifySort("Side","ACDB","BACD")
verifySort("Shares","CABD","ABDC")
verifySort("Avg. entry","ABDC","CABD")
verifySort("Market value","CABD","BACD")
verifySort("Gain / Loss","ACBD","BCAD")
local gainHeader=byText("Gain / Loss").parent
local minHeaderX=gainHeader.fields.point[2]
assert(E.portfolio.sort.column==6 and not E.portfolio.sort.descending)
assert(byText("Gain / Loss").parent.arrow[1]:IsShown())
assert(not byText("Asset").parent.arrow[1]:IsShown())
local trades=E.portfolio.trades
E.portfolio.trades={}
E.refresh()
assert(rowOrder()=="" and byText("No open positions."):IsShown())
E.portfolio.trades=trades
for id=501,522 do trades[#trades+1]={id=id,qty=1,price=10000} end
E.refresh()
frame.scripts.OnMouseWheel(frame,-1)
assert(rowOrder():sub(1,1)~="B")
gainHeader.scripts.OnClick()
assert(rowOrder():sub(1,1)=="A")
assert(byText("Market")).scripts.OnClick()
assert(not gainHeader.parent:IsShown())
assert(byText("Portfolio")).scripts.OnClick()
assert(gainHeader.parent:IsShown() and rowOrder():sub(1,1)=="A")
for _,item in ipairs(objects) do
    if item.fields.normal and item.fields.normal:find("SizeGrabber",1,true) then
        item.scripts.OnMouseDown(item,"LeftButton")
        assert(frame.fields.corner=="BOTTOMRIGHT")
        frame:SetSize(1100,650)
        item.scripts.OnMouseUp()
    end
end
assert(E.portfolio.window.width==1100 and E.portfolio.window.height==650)
assert(gainHeader.fields.point[2]>minHeaderX)
local gain=assert(byText("+0.5 $GC"))
assert(math.abs((gain.fields.point[2]+15)-(gainHeader.fields.point[2]+11+9))<.001)
icon.scripts.OnClick()
assert(not frame:IsShown())
E.showMinimap(false)
assert(not icon:IsShown())
