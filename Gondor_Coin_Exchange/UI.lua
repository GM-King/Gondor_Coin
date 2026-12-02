local _, E = ...
local frame, chart, search, rows, labels, ticket, dialog, status
local tab, mode, days, selected, offset = "Market", "Candles", 7, 2770, 0
local investedOnly, priceOrder = false, 0
local filterButton, sortButton, emptyList
local sortLabels = {[0]="Name A to Z", "Price low to high", "Price high to low"}
local assetPanel, minimapButton, portfolioHeaders, recoveryLabel
local portfolioPanel, portfolioEmpty
local portfolioColumns = {
    {key="text", title="Asset", start=0},
    {key="side", title="Side", start=.36},
    {key="shares", title="Shares", start=.47, numeric=true},
    {key="entry", title="Avg. entry", start=.57, numeric=true},
    {key="value", title="Market value", start=.71, numeric=true},
    {key="gain", title="Gain / Loss", start=.85, numeric=true},
}
local portfolioTop, rowHeight = 137, 27
local coinTexture = "Interface/AddOns/Gondor_Coin_Exchange/Media/Coin"
local prim, cursor = {line={},rect={}}, {line=0,rect=0}
local palette = {
    paper={.84,.87,.89,1}, muted={.55,.65,.68,1}, gold={.91,.75,.44,1},
    grid={.21,.25,.27,1}, up={.42,.91,.62,1}, down={1,.49,.48,1},
    background={.055,.075,.086,.98},
}
local function font(parent,point,x,y,template)
    local f = parent:CreateFontString(nil,"OVERLAY",template or "GameFontHighlightSmall")
    f:SetPoint(point,x,y)
    f:SetTextColor(unpack(palette.paper))
    return f
end
local function button(parent,title,x,y,w,clicked)
    local b = CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetSize(w,23)
    b:SetPoint("TOPLEFT",x,y)
    b:SetText(title)
    b:SetScript("OnClick",clicked)
    return b
end
local function plot(kind)
    cursor[kind] = cursor[kind]+1
    local p = prim[kind][cursor[kind]]
    if not p then
        p = kind=="line" and chart:CreateLine() or chart:CreateTexture(nil,"ARTWORK")
        prim[kind][cursor[kind]] = p
    end
    p:Show()
    return p
end
local function line(x,y,a,b,color)
    local p = plot("line")
    p:SetColorTexture(unpack(color))
    p:SetThickness(1.4)
    p:SetStartPoint("BOTTOMLEFT", chart, x,y)
    p:SetEndPoint("BOTTOMLEFT",chart,a,b)
end
local function rect(x,y,w,h,color)
    local p = plot("rect")
    p:SetColorTexture(unpack(color))
    p:ClearAllPoints()
    p:SetPoint("BOTTOMLEFT",x,y)
    p:SetSize(w,math.max(1,h))
end
local function age(at)
    local seconds = math.max(0,GetServerTime()-at)
    if seconds < 60 then return "Just now" end
    if seconds < 3600 then return math.floor(seconds/60).." min ago" end
    if seconds < E.day then return math.floor(seconds/3600).." hr ago" end
    return math.floor(seconds/E.day).." d ago"
end
local function chartDraw()
    for kind, pool in pairs(prim) do
        for i=1,cursor[kind] do pool[i]:Hide() end
        cursor[kind]=0
    end
    local period = days==1 and 3600 or E.day
    local last = math.floor(GetServerTime()/period)*period
    local endAt, start = last+period,last+period-days*E.day
    local points = E.candles(E.market.history[selected],period,start)
    local history, epoch = E.auctionator(selected)
    local ranges = {}
    if history and mode ~= "Supply" then
        local drawn = 0
        for day, high in pairs(history.h) do
            local at = tonumber(day) and epoch + tonumber(day)*E.day
            local low = history.l and history.l[day] or high
            if at and at >= start and at < endAt and E.int(low,1,E.limit) and E.int(high,low,E.limit) and drawn < 32 then
                ranges[#ranges+1] = {at=at,low=low,high=high}
                drawn = drawn+1
            end
        end
    end
    local supply = mode == "Supply"
    local minv, maxv = supply and 0 or math.huge, 0
    for _, bar in ipairs(points) do
        minv = supply and 0 or math.min(minv,bar.low)
        maxv = math.max(maxv,supply and bar.units or bar.high)
    end
    for _, range in ipairs(ranges) do minv,maxv=math.min(minv,range.low),math.max(maxv,range.high) end
    labels.empty:SetShown(#points==0 and #ranges==0)
    labels.legend:SetText(#ranges>0 and "Gold strokes · Auctionator daily ranges" or "")
    chart.cursorBars, chart.startAt, chart.endAt = points,start,endAt
    local w,h = chart:GetSize()
    for i,label in ipairs(labels.axis) do
        local y = (i-1)*h/4
        line(0,y,w,y,palette.grid)
        label:ClearAllPoints()
        label:SetPoint("BOTTOMLEFT",w+7,y-5)
        label:SetText(maxv>0 and (supply and math.floor(minv+(maxv-minv)*(i-1)/4) or E.money(minv+(maxv-minv)*(i-1)/4)) or "")
    end
    for i,label in ipairs(labels.timeline) do
        local at = start + (i-1)*(endAt-start-period)/2
        label:SetText(date(days==1 and "%H:%M" or "%b %d",at))
    end
    local function x(at) return (at-start+period/2)*w/(endAt-start) end
    local function y(value) return 7+(value-minv)*(h-14)/math.max(maxv-minv,1) end
    local width = math.min(15,w*period/(endAt-start)*.55)
    local previous
    for _, bar in ipairs(points) do
        local a = x(bar.at)
        local color = bar.close>=bar.open and palette.up or palette.down
        if supply then rect(a-width/2,0,width,y(bar.units),palette.up)
        elseif mode=="Candles" then
            line(a,y(bar.low),a,math.max(y(bar.low)+1,y(bar.high)),color)
            rect(a-width/2,y(math.min(bar.open,bar.close)),width,math.abs(y(bar.close)-y(bar.open)),color)
        elseif previous and bar.at-previous.at==period then
            line(x(previous.at),y(previous.close),a,y(bar.close),palette.up)
        else rect(a-2,y(bar.close),4,4,palette.up) end
        previous=bar
    end
    for _, range in ipairs(ranges) do
        local a = math.min(w-2,math.max(1,x(range.at)))
        line(a,y(range.low),a,math.max(y(range.low)+2,y(range.high)),palette.gold)
    end
end
local function copyBox(title, values, writable)
    if not dialog then
        dialog=CreateFrame("Frame",nil,frame,"BackdropTemplate")
        dialog:SetSize(650,210)
        dialog:SetPoint("CENTER")
        dialog:SetFrameStrata("DIALOG")
        dialog:SetBackdrop({bgFile="Interface/Buttons/WHITE8x8",edgeFile="Interface/Buttons/WHITE8x8",edgeSize=1})
        dialog:SetBackdropColor(.08,.11,.13,1)
        dialog.title=font(dialog,"TOPLEFT",20,-18,"GameFontNormalLarge")
        dialog.edit=CreateFrame("EditBox",nil,dialog,"InputBoxTemplate")
        dialog.edit:SetSize(601,28)
        dialog.edit:SetPoint("TOPLEFT",24,-72)
        dialog.edit:SetAutoFocus(false)
        dialog.edit:SetMaxLetters(3600)
        button(dialog,"Close",532,-158,100,function() dialog:Hide() end)
        dialog.next=button(dialog,"Next chunk",150,-158,110,function()
            if dialog.index < #dialog.values then
                dialog.index=dialog.index+1
                dialog.title:SetText(dialog.caption .. " · " .. dialog.index .. "/" .. #dialog.values)
                dialog.edit:SetText(dialog.values[dialog.index]); dialog.edit:HighlightText()
            end
        end)
        dialog.save=button(dialog,"Save link",20,-158,100,function()
            E.status=E.link(dialog.edit:GetText():match("^%s*(.-)%s*$"))
            E.publish()
            dialog:Hide()
            E.refresh()
        end)
    end
    dialog.values,dialog.index,dialog.caption=values,1,title
    dialog.title:SetText(title .. (#values>1 and " · 1/" .. #values or ""))
    dialog.edit:SetText(values[1] or "")
    dialog.save:SetShown(writable)
    dialog.next:SetShown(#values>1)
    dialog:Show()
    dialog.edit:SetFocus()
    dialog.edit:HighlightText()
end
local function review(side, action)
    ticket.pending=nil
    local qty = tonumber(ticket.qty:GetText())
    local now = GetServerTime()
    local q, reason = E.quote(selected,now)
    if not q or not E.int(qty,1,100000) then
        E.status=reason or "Enter a whole share quantity."
        E.refresh()
        return
    end
    local order={id=selected,qty=qty*side,price=q.price,at=q.at,serial=#E.portfolio.trades,action=action}
    local ok, errorMessage=E.checkTrade(order,now)
    if not ok then
        E.status=errorMessage
        E.refresh()
        return
    end
    E.status=nil
    ticket.pending=order
    local caption=action=="short" and "Confirm short · Reserve " or action=="cover" and "Confirm cover · " or
        side==1 and "Confirm buy · " or "Confirm sell · "
    ticket.confirm:SetText(caption .. E.money(q.price*qty))
    E.refresh()
end
local function setTab(which)
    tab,offset=which,0
    if ticket then ticket.pending=nil end
    E.refresh()
end
local function portfolioSort()
    local saved=E.portfolio.sort
    if type(saved)=="table" and portfolioColumns[saved.column] and type(saved.descending)=="boolean" then
        return saved.column,saved.descending
    end
    return 1,false
end

local function sortPositions(data, column, descending)
    local key=portfolioColumns[column].key
    table.sort(data,function(a,b)
        local first,second=a[key],b[key]
        if first~=second then
            if first==nil or second==nil then return first~=nil end
            if descending then return first>second end
            return first<second
        end
        if a.text~=b.text then return a.text<b.text end
        return tostring(a.id)<tostring(b.id)
    end)
end

local function build()
    frame=CreateFrame("Frame","GondorCoinExchangeFrame",UIParent,"BackdropTemplate")
    frame:SetSize(940,568)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetClampedToScreen(true)
    local prefs=E.portfolio.window or {}
    E.portfolio.window=prefs
    local function fit()
        local availableWidth,availableHeight=UIParent:GetWidth(),UIParent:GetHeight()
        local scale=math.min(1,availableWidth/960,availableHeight/588)
        frame:SetScale(scale)
        local maxWidth,maxHeight=availableWidth/scale-16,availableHeight/scale-16
        frame:SetResizeBounds(940,568,maxWidth,maxHeight)
        frame:SetSize(math.max(940,math.min(prefs.width or 940,maxWidth)),
            math.max(568,math.min(prefs.height or 568,maxHeight)))
    end
    fit()
    frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    frame:SetScript("OnEvent",fit)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart",frame.StartMoving)
    frame:SetScript("OnDragStop",frame.StopMovingOrSizing)
    frame:SetBackdrop({bgFile="Interface/Buttons/WHITE8x8",edgeFile="Interface/Buttons/WHITE8x8",edgeSize=1})
    frame:SetBackdropColor(unpack(palette.background))
    frame:SetBackdropBorderColor(unpack(palette.grid))
    local close=CreateFrame("Button",nil,frame,"UIPanelCloseButton")
    close:SetPoint("TOPRIGHT",-6,-6)
    tinsert(UISpecialFrames,frame:GetName())
    local emblem=frame:CreateTexture(nil,"ARTWORK")
    emblem:SetPoint("TOPLEFT",16,-13)
    emblem:SetSize(32,32)
    emblem:SetTexture(coinTexture)
    font(frame,"TOPLEFT",57,-19,"GameFontNormalLarge"):SetText("Gondor Coin Exchange")
    labels={cash=font(frame,"TOPRIGHT",-50,-24), heading=font(frame,"TOPLEFT",280,-100,"GameFontNormalLarge"),
        sub=font(frame,"TOPLEFT",280,-127), axis={}}
    for i, title in ipairs({"Market","Portfolio","Guild Standings"}) do
        button(frame,title,16+(i-1)*114,-58,107,function() setTab(title) end)
    end
    button(frame,"Sync at AH",726,-58,93,function() E.scanStatus(E.startScan()) end)
    button(frame,"Discord",825,-58,96,function() E.command("sync") end)
    status=font(frame,"BOTTOMLEFT",17,18)
    recoveryLabel=font(frame,"BOTTOMLEFT",17,39)
    portfolioPanel=CreateFrame("Frame",nil,frame,"BackdropTemplate")
    portfolioPanel:SetPoint("TOPLEFT",11,-93)
    portfolioPanel:SetPoint("BOTTOMRIGHT",-11,54)
    portfolioPanel:SetFrameLevel(frame:GetFrameLevel())
    portfolioPanel:SetBackdrop({bgFile="Interface/Buttons/WHITE8x8",edgeFile="Interface/Buttons/WHITE8x8",edgeSize=1})
    portfolioPanel:SetBackdropColor(.108,.129,.171,1)
    portfolioPanel:SetBackdropBorderColor(.29,.35,.45,1)
    local headerBand=portfolioPanel:CreateTexture(nil,"ARTWORK")
    headerBand:SetPoint("TOPLEFT",1,-1)
    headerBand:SetPoint("TOPRIGHT",-1,-1)
    headerBand:SetHeight(34)
    headerBand:SetColorTexture(.19,.24,.32,1)
    portfolioEmpty=font(portfolioPanel,"TOPLEFT",13,-54)
    portfolioEmpty:SetText("No open positions.")
    portfolioHeaders={}
    for index,column in ipairs(portfolioColumns) do
        local header=CreateFrame("Button",nil,portfolioPanel)
        header:SetHeight(32)
        header.title=font(header,"LEFT",9,0,"GameFontHighlight")
        header.title:SetText(column.title)
        header:SetHighlightTexture("Interface/Buttons/WHITE8x8")
        header:GetHighlightTexture():SetVertexColor(.67,.79,.94,.17)
        header.arrow={}
        for line=1,4 do
            local strip=header:CreateTexture(nil,"ARTWORK")
            strip:SetColorTexture(unpack(palette.gold))
            strip:SetSize(line*2,1)
            header.arrow[line]=strip
        end
        header:SetScript("OnClick",function()
            local active,descending=portfolioSort()
            local nextDescending=column.numeric==true
            if active==index then nextDescending=not descending end
            E.portfolio.sort={column=index,descending=nextDescending}
            offset=0
            E.refresh()
        end)
        portfolioHeaders[index]=header
    end
    assetPanel=CreateFrame("Frame",nil,frame,"BackdropTemplate")
    assetPanel:SetPoint("TOPLEFT",11,-91)
    assetPanel:SetPoint("BOTTOMLEFT",11,28)
    assetPanel:SetWidth(242)
    assetPanel:SetFrameLevel(frame:GetFrameLevel())
    assetPanel:SetBackdrop({bgFile="Interface/Buttons/WHITE8x8",edgeFile="Interface/Buttons/WHITE8x8",edgeSize=1})
    assetPanel:SetBackdropColor(.095,.133,.166,1)
    assetPanel:SetBackdropBorderColor(.25,.34,.42,1)
    search=CreateFrame("EditBox",nil,frame,"InputBoxTemplate")
    search:SetSize(222,25)
    search:SetPoint("TOPLEFT",23,-97)
    search:SetAutoFocus(false)
    search:SetScript("OnTextChanged",function() offset=0; E.refresh() end)
    filterButton=button(frame,"All assets",16,-127,104,function()
        investedOnly=not investedOnly
        offset=0
        E.refresh()
    end)
    sortButton=button(frame,sortLabels[priceOrder],125,-127,122,function()
        priceOrder=(priceOrder+1)%3
        offset=0
        E.refresh()
    end)
    emptyList=font(frame,"TOPLEFT",24,-164)
    rows={}
    local function createRow(i)
        local b=CreateFrame("Button",nil,frame)
        b:SetPoint("TOPLEFT",15,-130-(i-1)*27)
        b:SetSize(232,26)
        b:SetHighlightTexture("Interface/Buttons/WHITE8x8")
        b:GetHighlightTexture():SetVertexColor(.67,.79,.94,.16)
        b.selected=b:CreateTexture(nil,"BACKGROUND")
        b.selected:SetAllPoints()
        b.selected:SetColorTexture(.22,.36,.53,1)
        b.stripe=b:CreateTexture(nil,"BACKGROUND")
        b.stripe:SetAllPoints()
        b.stripe:SetColorTexture(.145,.172,.222,1)
        b.text=font(b,"LEFT",9,0,"GameFontHighlight")
        b.text:SetJustifyH("LEFT")
        b.text:SetWordWrap(false)
        b.price=font(b,"LEFT",9,-6)
        b.price:SetTextColor(unpack(palette.muted))
        b.columns={}
        for j=2,#portfolioColumns do b.columns[j]=font(b,"LEFT",0,0) end
        b.pin=CreateFrame("Button",nil,b)
        b.pin:SetSize(32,24)
        b.pin:SetPoint("RIGHT",-3,0)
        b.pin:SetHighlightTexture("Interface/Buttons/WHITE8x8")
        b.pin:GetHighlightTexture():SetVertexColor(.8,.87,1,.18)
        b.pin.mark={}
        for j,shape in ipairs({{12,4,5},{6,7,0},{2,7,-6}}) do
            local part=b.pin:CreateTexture(nil,"ARTWORK")
            part:SetSize(shape[1],shape[2])
            part:SetPoint("CENTER",0,shape[3])
            b.pin.mark[j]=part
        end
        b.pin:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:SetText(b.data and b.data.pinned and "Unpin asset" or "Pin asset")
            GameTooltip:Show()
        end)
        b.pin:SetScript("OnLeave",function() GameTooltip:Hide() end)
        b.pin:SetScript("OnClick",function()
            if not b.data then return end
            local id=b.data.id
            local pins=E.portfolio.pins or {}
            if pins[id] then pins[id]=nil else pins[id]=true end
            E.portfolio.pins=pins
            offset=0
            GameTooltip:Hide()
            E.refresh()
        end)
        b:SetScript("OnClick",function()
            if b.data and tab=="Market" then
                selected=b.data.id; ticket.pending=nil; E.requestHistory(selected); E.refresh()
            elseif b.data and tab=="Guild Standings" then
                local descriptions={}
                for _, r in ipairs(b.data.chars) do
                    descriptions[#descriptions+1]=r.name.."  ·  "..E.money(r.total).."  ·  "..age(r.at)
                end
                labels.heading:SetText(b.data.name)
                labels.sub:ClearAllPoints()
                labels.sub:SetPoint("TOPLEFT",450,-127)
                labels.sub:SetText(table.concat(descriptions,"\n"))
            end
        end)
        rows[i]=b
    end
    frame.createRow=createRow
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel",function(_,delta)
        offset=math.max(0,math.min(frame.maxOffset or 0,offset-delta*3)); E.refresh()
    end)
    chart=CreateFrame("Frame",nil,frame)
    chart:SetPoint("TOPLEFT",280,-206)
    chart:SetPoint("BOTTOMRIGHT",-113,124)
    chart:EnableMouse(true)
    labels.empty=font(chart,"CENTER",0,0)
    labels.empty:SetText("Visit the Auction House to start price history.")
    labels.legend=font(chart,"BOTTOMLEFT",0,-36)
    labels.timeline={
        font(chart,"BOTTOMLEFT",0,-17),
        font(chart,"BOTTOM",0,-17),
        font(chart,"BOTTOMRIGHT",0,-17),
    }
    for i=1,5 do
        labels.axis[i]=font(chart,"BOTTOMLEFT",554,(i-1)*238/4-5)
    end
    local function hideQuote(self)
        self:SetScript("OnUpdate",nil)
        self.hovered=nil
        GameTooltip:Hide()
    end
    chart:SetScript("OnLeave",hideQuote)
    chart:SetScript("OnHide",hideQuote)
    local function showQuote(self,elapsed)
        self.hoverElapsed=(self.hoverElapsed or 0)+elapsed
        if self.hoverElapsed < .08 or not self.cursorBars then return end
        self.hoverElapsed=0
        local x=GetCursorPosition()/self:GetEffectiveScale()-self:GetLeft()
        local at=self.startAt+x*(self.endAt-self.startAt)/self:GetWidth()
        local bucket=days==1 and 3600 or E.day
        for _, bar in ipairs(self.cursorBars) do
            if at>=bar.at and at<bar.at+bucket then
                if self.hovered==bar then return end
                self.hovered=bar
                GameTooltip:SetOwner(self,"ANCHOR_CURSOR")
                GameTooltip:SetText(date("%b %d, %H:%M",bar.at))
                for _, field in ipairs({"open","high","low","close"}) do GameTooltip:AddLine(field.."  "..E.money(bar[field]),1,1,1) end
                GameTooltip:AddLine(bar.units.." listed",.7,.9,.8)
                GameTooltip:Show()
                return
            end
        end
        self.hovered=nil
        GameTooltip:Hide()
    end
    chart:SetScript("OnEnter",function(self) self:SetScript("OnUpdate",showQuote) end)
    chart.buttons={}
    for i, label in ipairs({"Candles","Line","Supply"}) do
        chart.buttons[#chart.buttons+1]=button(frame,label,280+(i-1)*79,-159,75,function() mode=label; E.refresh() end)
    end
    for i, count in ipairs({1,7,30}) do
        chart.buttons[#chart.buttons+1]=button(frame,count.."D",680+(i-1)*49,-159,44,function() days=count; E.refresh() end)
    end
    ticket={}
    ticket.qty=CreateFrame("EditBox",nil,frame,"InputBoxTemplate")
    ticket.qty:SetSize(66,25)
    ticket.qty:SetPoint("TOPLEFT",288,-489)
    ticket.qty:SetNumeric(true)
    ticket.qty:SetAutoFocus(false)
    ticket.qty:SetNumber(1)
    ticket.qty:SetScript("OnTextChanged",function()
        ticket.pending=nil
        E.refresh()
    end)
    ticket.buy=button(frame,"Buy shares",364,-491,100,function() review(1,ticket.buyAction) end)
    ticket.sell=button(frame,"Sell shares",471,-491,100,function() review(-1,ticket.sellAction) end)
    ticket.confirm=button(frame,"Confirm",581,-491,335,function()
        local ok,reason=E.trade(ticket.pending,GetServerTime())
        E.status=ok and "Trade filled." or reason
        ticket.pending=nil
        if ok then E.publish() end
        E.refresh()
    end)
    for control, x in pairs({[ticket.qty]=288,[ticket.buy]=364,[ticket.sell]=471,[ticket.confirm]=581}) do
        control:ClearAllPoints()
        control:SetPoint("BOTTOMLEFT",x,54)
    end
    local grip=CreateFrame("Button",nil,frame)
    grip:SetSize(19,19)
    grip:SetPoint("BOTTOMRIGHT",-4,4)
    grip:SetNormalTexture("Interface/ChatFrame/UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface/ChatFrame/UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface/ChatFrame/UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown",function(_,buttonName)
        if buttonName=="LeftButton" then frame:StartSizing("BOTTOMRIGHT") end
    end)
    local function finishResize()
        frame:StopMovingOrSizing()
        prefs.width,prefs.height=frame:GetSize()
    end
    grip:SetScript("OnMouseUp",finishResize)
    grip:SetScript("OnHide",finishResize)
    frame:SetScript("OnSizeChanged",function() E.refresh() end)
end
function E.refresh()
    if not frame or not frame:IsShown() or not E.active then return end
    local data,marketMode = {},tab=="Market"
    local portfolioMode=tab=="Portfolio"
    labels.heading:SetShown(not portfolioMode)
    labels.sub:SetShown(not portfolioMode)
    labels.sub:ClearAllPoints()
    labels.sub:SetPoint("TOPLEFT",marketMode and 280 or 450,-127)
    local positions,cash,locked = E.holdings()
    local balance=cash and ("Available  "..E.money(cash-locked)..
        ((portfolioMode or locked>0) and ("  ·  Locked  "..E.money(locked)) or "")) or "Enable Gondor PvP for your balance"
    if portfolioMode then balance=balance.."  ·  Net worth  "..E.money(E.valuation()) end
    labels.cash:SetText(balance)
    chart:SetShown(marketMode)
    assetPanel:SetShown(marketMode)
    portfolioPanel:SetShown(portfolioMode)
    portfolioEmpty:Hide()
    local recovery, blocked=E.journalStatus()
    recoveryLabel:SetText(recovery)
    recoveryLabel:SetTextColor(unpack(blocked and palette.gold or palette.muted))
    recoveryLabel:SetShown(portfolioMode)
    local rowWidth=frame:GetWidth()-34
    search:SetShown(marketMode)
    filterButton:SetShown(marketMode)
    sortButton:SetShown(marketMode)
    emptyList:Hide()
    for _,b in ipairs(chart.buttons) do b:SetShown(marketMode) end
    for _,f in ipairs({ticket.qty,ticket.buy,ticket.sell,ticket.confirm}) do f:SetShown(marketMode) end
    if marketMode then
        data=E.marketRows(search:GetText():lower(),positions,investedOnly,priceOrder)
        filterButton:SetText(investedOnly and "My positions" or "All assets")
        sortButton:SetText(sortLabels[priceOrder])
        emptyList:SetText(investedOnly and "No matching open positions." or "No matching assets.")
        emptyList:SetShown(#data==0)
        labels.heading:SetText(E.name(selected))
        local q, reason=E.quote(selected,GetServerTime())
        labels.sub:SetText(q and (E.money(q.price).." per share  ·  "..q.units.." listed  ·  "..age(q.at)) or reason)
        local held=positions[selected] and positions[selected].qty or 0
        ticket.buyAction=held<0 and "cover" or nil
        ticket.sellAction=held<=0 and type(selected)=="number" and "short" or nil
        ticket.buy:SetText(ticket.buyAction and "Buy to cover" or "Buy shares")
        ticket.sell:SetText(ticket.sellAction and "Sell short" or "Sell shares")
        ticket.buy:SetEnabled(not blocked and q~=nil and cash~=nil)
        ticket.sell:SetEnabled(not blocked and q~=nil and cash~=nil and (held>0 or ticket.sellAction~=nil))
        ticket.confirm:SetShown(ticket.pending~=nil)
        chartDraw()
    elseif tab=="Portfolio" then
        local active,descending=portfolioSort()
        for index,header in ipairs(portfolioHeaders) do
            local start=portfolioColumns[index].start
            local nextColumn=portfolioColumns[index+1]
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT",4+rowWidth*start,-2)
            header:SetWidth(rowWidth*((nextColumn and nextColumn.start or 1)-start))
            header.title:SetTextColor(unpack(index==active and palette.gold or palette.paper))
            for line,strip in ipairs(header.arrow) do
                strip:ClearAllPoints()
                strip:SetPoint("RIGHT",-8,descending and line-2.5 or 2.5-line)
                strip:SetShown(index==active)
            end
        end
        for id,p in pairs(positions) do
            if p.qty~=0 then
                local q=E.market.valuations[id]
                local val=q and p.qty*q.price
                local name=E.name(id)
                local short=p.qty<0
                local qty=math.abs(p.qty)
                local gain=val and (short and p.basis+val or val-p.basis)
                data[#data+1]={id=id,text=name,side=short and "Short" or "Long",shares=qty,
                    entry=p.basis/qty,value=val,gain=gain}
            end
        end
        sortPositions(data,active,descending)
        portfolioEmpty:SetShown(#data==0)
    else
        data=E.standings()
        labels.heading:SetText("Guild Standings")
        labels.sub:SetText("Net worth at each member’s last reported prices.\nSelect a row to see contributing characters.")
        for _, row in ipairs(data) do
            row.text=("%d.  %s  ·  %s  ·  %s%s"):format(row.rank,row.name,E.money(row.total),age(row.at),
                row.oldest>0 and GetServerTime()-row.oldest>=E.day and "  ·  Stale price" or "")
        end
    end
    local top=marketMode and 156 or portfolioMode and portfolioTop or 130
    local visible=math.floor((frame:GetHeight()-top-(portfolioMode and 56 or 28))/rowHeight)
    frame.maxOffset=math.max(0,#data-visible)
    offset=math.min(offset,frame.maxOffset)
    for i=#rows+1,math.min(#data,visible) do frame.createRow(i) end
    for i,b in ipairs(rows) do
        local row=i<=visible and data[offset+i] or nil
        b.data=row
        b:SetShown(row~=nil)
        b.pin:SetShown(marketMode and row~=nil)
        b.price:SetShown(marketMode and row~=nil)
        b.selected:SetShown(marketMode and row~=nil and row.id==selected)
        b.stripe:SetShown(portfolioMode and row~=nil and (i+offset)%2==0)
        for _,column in pairs(b.columns) do column:SetShown(portfolioMode and row~=nil) end
        b:SetWidth(portfolioMode and rowWidth or tab=="Guild Standings" and 400 or 232)
        if b.layoutTab~=tab or b.layoutWidth~=rowWidth then
            b.layoutTab,b.layoutWidth=tab,rowWidth
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT",15,-top-(i-1)*rowHeight)
            b.text:ClearAllPoints()
            b.text:SetPoint("LEFT",9,marketMode and 6 or 0)
            if marketMode then b.text:SetPoint("RIGHT",-55,6) end
            if portfolioMode then
                b.text:SetPoint("RIGHT",-(rowWidth*(1-portfolioColumns[2].start)+5),0)
                for index,column in pairs(b.columns) do
                    column:ClearAllPoints()
                    column:SetPoint("LEFT",9+rowWidth*portfolioColumns[index].start,0)
                end
            end
        end
        if row then
            b.text:SetText(row.text)
            b.text:SetTextColor(unpack((row.pinned or row.own or (marketMode and row.id==selected)) and palette.gold or palette.paper))
            if marketMode then
                for _, part in ipairs(b.pin.mark) do
                    part:SetColorTexture(unpack(row.pinned and palette.gold or palette.muted))
                end
                b.price:SetText(E.money(row.price))
            elseif portfolioMode then
                b.columns[2]:SetText(row.side)
                b.columns[3]:SetText(tostring(row.shares))
                b.columns[4]:SetText(E.money(row.entry))
                b.columns[5]:SetText(E.money(row.value))
                b.columns[6]:SetText((row.gain and row.gain>0 and "+" or "")..E.money(row.gain))
                b.columns[6]:SetTextColor(unpack(row.gain and
                    (row.gain>0 and palette.up or row.gain<0 and palette.down or palette.paper) or palette.muted))
            end
        end
    end
    status:SetText(E.status or "")
end
function E.close()
    if dialog then dialog:Hide() end
    if frame then frame:Hide() end
end
function E.command(input)
    if not frame then build() end
    frame:Show()
    if input=="ranks" then setTab("Guild Standings")
    elseif input=="link" then copyBox("Paste your private /war link code",{},true)
    elseif input=="sync" then
        local chunks,errorMessage=E.export()
        if chunks then copyBox("Copy into Discord /war sync",chunks,false)
        else E.status=errorMessage end
    elseif input=="scan" then E.scanStatus(E.startScan())
    else setTab("Market"); E.requestHistory(selected) end
    E.refresh()
end

function E.showMinimap(active)
    if not minimapButton and active and Minimap then
        local position=E.portfolio.minimap or {}
        E.portfolio.minimap=position
        local button=CreateFrame("Button","GondorCoinMinimapButton",Minimap)
        minimapButton=button
        button:SetSize(32,32)
        button:SetFrameStrata("MEDIUM")
        button:SetFrameLevel(8)
        button:SetMovable(true)
        button:SetClampedToScreen(true)
        if position.x and position.y then
            button:SetPoint("CENTER",Minimap,"CENTER",position.x,position.y)
        else
            button:SetPoint("BOTTOMLEFT",Minimap,"BOTTOMLEFT",-4,3)
        end
        local art=button:CreateTexture(nil,"ARTWORK")
        art:SetSize(24,24)
        art:SetPoint("CENTER",1,-1)
        art:SetTexture(coinTexture)
        local border=button:CreateTexture(nil,"OVERLAY")
        border:SetSize(55,55)
        border:SetPoint("TOPLEFT")
        border:SetTexture("Interface/Minimap/MiniMap-TrackingBorder")
        button:SetHighlightTexture("Interface/Minimap/UI-Minimap-ZoomButton-Highlight","ADD")
        button:RegisterForClicks("LeftButtonUp")
        button:RegisterForDrag("LeftButton")
        local dragged
        button:SetScript("OnMouseDown",function() dragged=false end)
        button:SetScript("OnDragStart",function(self) dragged=true; self:StartMoving() end)
        button:SetScript("OnDragStop",function(self)
            self:StopMovingOrSizing()
            local x,y=self:GetCenter()
            local mx,my=Minimap:GetCenter()
            if not x or not mx then return end
            position.x,position.y=x-mx,y-my
            self:ClearAllPoints()
            self:SetPoint("CENTER",Minimap,"CENTER",position.x,position.y)
        end)
        button:SetScript("OnClick",function()
            if dragged or not E.active then return end
            if frame and frame:IsShown() then E.close() else E.command("") end
        end)
        button:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_LEFT")
            GameTooltip:SetText("Gondor Coin Exchange")
            GameTooltip:AddLine("Click to toggle the exchange")
            GameTooltip:AddLine("Drag to move")
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    if minimapButton then minimapButton:SetShown(active) end
end
