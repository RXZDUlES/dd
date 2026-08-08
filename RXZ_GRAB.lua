-- ============================================================
-- RXZ GRAB
-- ============================================================
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local lp = Players.LocalPlayer

local keybindFile = "RXZ_GRAB_Keybind.txt"

-- ==================== SETTINGS ====================
local STEAL_RADIUS = 63
local STEAL_DURATION = 1.3

local AutoGrabEnabled = false
local isStealing = false
local StealData = {}
local isMinimized = false

local CurrentKeybind = Enum.KeyCode.G
local WaitingForKeybind = false

-- ==================== COLORS ====================
local NEON_PURPLE  = Color3.fromRGB(190, 80, 255)
local MAIN_TEXT    = Color3.fromRGB(255, 255, 255)
local MUTED_TEXT   = Color3.fromRGB(220, 210, 240)
local STATUS_GREEN = Color3.fromRGB(0, 255, 140)
local STATUS_RED   = Color3.fromRGB(255, 70, 100)
local GLASS_COLOR  = Color3.fromRGB(12, 8, 20)

local function loadKeybind()
    if isfile and isfile(keybindFile) then
        local ok, data = pcall(function() return readfile(keybindFile) end)
        if ok and data then
            for _, enum in ipairs(Enum.KeyCode:GetEnumItems()) do
                if enum.Name == data then CurrentKeybind = enum break end
            end
        end
    end
end

local function saveKeybind()
    if writefile then
        pcall(function() writefile(keybindFile, CurrentKeybind.Name) end)
    end
end

loadKeybind()

-- ==================== AUTO GRAB CORE ====================
local function getHRP()
    local c = lp.Character
    if c then return c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("UpperTorso") or c:FindFirstChild("Torso") end
    return nil
end

local function isMyPlotByName(pn)
    local plots = workspace:FindFirstChild("Plots")
    if not plots then return false end
    local plot = plots:FindFirstChild(pn)
    if not plot then return false end
    local sign = plot:FindFirstChild("PlotSign")
    if sign then
        local yb = sign:FindFirstChild("YourBase")
        if yb and yb:IsA("BillboardGui") then return yb.Enabled == true end
    end
    return false
end

local function findNearestPrompt()
    local hrp = getHRP()
    if not hrp then return nil end
    local plots = workspace:FindFirstChild("Plots")
    if not plots then return nil end
    local nearest, dist = nil, math.huge
    for _, plot in ipairs(plots:GetChildren()) do
        if isMyPlotByName(plot.Name) then continue end
        local pods = plot:FindFirstChild("AnimalPodiums")
        if not pods then continue end
        for _, pod in ipairs(pods:GetChildren()) do
            local base = pod:FindFirstChild("Base")
            if not base then continue end
            local spawn = base:FindFirstChild("Spawn")
            if not spawn then continue end
            local d = (spawn.Position - hrp.Position).Magnitude
            if d <= STEAL_RADIUS and d < dist then
                local att = spawn:FindFirstChild("PromptAttachment")
                if att then
                    for _, p in ipairs(att:GetChildren()) do
                        if p:IsA("ProximityPrompt") and p.ActionText and p.ActionText:find("Steal") then
                            nearest, dist = p, d
                        end
                    end
                end
            end
        end
    end
    return nearest
end

-- ==================== PROGRESS UI (hidden unless stealing) ====================
local progressGui = Instance.new("ScreenGui")
progressGui.Name = "RXZ_GRAB_Progress"
progressGui.ResetOnSpawn = false
progressGui.DisplayOrder = 999998
progressGui.IgnoreGuiInset = true
progressGui.Parent = lp:WaitForChild("PlayerGui")

local progressBarBg = Instance.new("Frame", progressGui)
progressBarBg.Size = UDim2.new(0, 240, 0, 16)
progressBarBg.Position = UDim2.new(0.5, -120, 0, 24)
progressBarBg.BackgroundColor3 = Color3.fromRGB(10, 8, 16)
progressBarBg.BackgroundTransparency = 0.2
progressBarBg.BorderSizePixel = 0
progressBarBg.Visible = false
Instance.new("UICorner", progressBarBg).CornerRadius = UDim.new(0, 8)
local pbStroke = Instance.new("UIStroke", progressBarBg)
pbStroke.Color = NEON_PURPLE
pbStroke.Thickness = 1.2

local progressFill = Instance.new("Frame", progressBarBg)
progressFill.Size = UDim2.new(0, 0, 1, 0)
progressFill.BackgroundColor3 = STATUS_GREEN
progressFill.BorderSizePixel = 0
Instance.new("UICorner", progressFill).CornerRadius = UDim.new(0, 8)

local percentLabel = Instance.new("TextLabel", progressBarBg)
percentLabel.Size = UDim2.new(1, 0, 1, 0)
percentLabel.BackgroundTransparency = 1
percentLabel.Font = Enum.Font.GothamBold
percentLabel.TextSize = 11
percentLabel.TextColor3 = MAIN_TEXT
percentLabel.Text = "0%"

local function showProgress(v)
    progressBarBg.Visible = v
end

local function updateProgressBar(p)
    progressFill.Size = UDim2.new(p, 0, 1, 0)
    percentLabel.Text = math.floor(p * 100) .. "%"
end

local function executeSteal(prompt)
    if isStealing then return end
    if not StealData[prompt] then
        StealData[prompt] = {hold = {}, trigger = {}, ready = true}
        if getconnections then
            for _, c in ipairs(getconnections(prompt.PromptButtonHoldBegan)) do
                if c.Function then table.insert(StealData[prompt].hold, c.Function) end
            end
            for _, c in ipairs(getconnections(prompt.Triggered)) do
                if c.Function then table.insert(StealData[prompt].trigger, c.Function) end
            end
        end
    end
    local data = StealData[prompt]
    if not data.ready then return end
    data.ready = false
    isStealing = true
    local startTime = tick()
    task.spawn(function()
        updateProgressBar(0)
        showProgress(true)
        for _, f in ipairs(data.hold) do pcall(f) end
        while tick() - startTime < STEAL_DURATION do
            local p = math.clamp((tick() - startTime) / STEAL_DURATION, 0, 1)
            updateProgressBar(p)
            task.wait()
        end
        updateProgressBar(1)
        for _, f in ipairs(data.trigger) do pcall(f) end
        task.wait(0.05)
        showProgress(false)
        updateProgressBar(0)
        data.ready = true
        isStealing = false
    end)
end

local heartbeatConn
local function startAutoGrab()
    if heartbeatConn then return end
    heartbeatConn = RunService.Heartbeat:Connect(function()
        if isStealing then return end
        local ok, prompt = pcall(findNearestPrompt)
        if ok and prompt then pcall(executeSteal, prompt) end
    end)
end

local function stopAutoGrab()
    if heartbeatConn then heartbeatConn:Disconnect() heartbeatConn = nil end
    isStealing = false
    showProgress(false)
    updateProgressBar(0)
end

-- ==================== MAIN UI ====================
pcall(function()
    for _, old in ipairs(lp:WaitForChild("PlayerGui"):GetChildren()) do
        if old.Name == "RXZ_GRAB" then old:Destroy() end
    end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "RXZ_GRAB"
gui.ResetOnSpawn = false
gui.DisplayOrder = 999999
gui.IgnoreGuiInset = true
gui.Parent = lp:WaitForChild("PlayerGui")

local PW, PH = 240, 148
local MINI_H = 40

local dp = Instance.new("ImageLabel", gui)
dp.Name = "MainFrame"
dp.Size = UDim2.new(0, PW, 0, PH)
dp.Position = UDim2.new(0.5, -PW/2, 0.5, -PH/2)
dp.BackgroundColor3 = Color3.fromRGB(15, 12, 25)
dp.Image = "rbxassetid://132826602147402"
dp.ScaleType = Enum.ScaleType.Crop
dp.Active = true
dp.ClipsDescendants = true
Instance.new("UICorner", dp).CornerRadius = UDim.new(0, 14)
local dpSt = Instance.new("UIStroke", dp)
dpSt.Color = NEON_PURPLE
dpSt.Thickness = 1.6

-- Drag
local dragging, dragStart, startPos
dp.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = dp.Position
        local conn
        conn = input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
                conn:Disconnect()
            end
        end)
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        dp.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

-- Header
local header = Instance.new("Frame", dp)
header.Size = UDim2.new(1, 0, 0, 34)
header.BackgroundTransparency = 1

local titleLbl = Instance.new("TextLabel", header)
titleLbl.Size = UDim2.new(1, -44, 1, 0)
titleLbl.Position = UDim2.new(0, 12, 0, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.Text = "RXZ GRAB"
titleLbl.TextColor3 = MAIN_TEXT
titleLbl.Font = Enum.Font.GothamBlack
titleLbl.TextSize = 13
titleLbl.TextXAlignment = Enum.TextXAlignment.Left

local minimizeBtn = Instance.new("TextButton", header)
minimizeBtn.Size = UDim2.new(0, 22, 0, 22)
minimizeBtn.Position = UDim2.new(1, -30, 0.5, -11)
minimizeBtn.BackgroundColor3 = GLASS_COLOR
minimizeBtn.BackgroundTransparency = 0.4
minimizeBtn.Text = "−"
minimizeBtn.TextColor3 = MAIN_TEXT
minimizeBtn.Font = Enum.Font.GothamBold
minimizeBtn.TextSize = 15
Instance.new("UICorner", minimizeBtn).CornerRadius = UDim.new(0, 6)
local minStr = Instance.new("UIStroke", minimizeBtn)
minStr.Color = NEON_PURPLE
minStr.Thickness = 1

-- Content
local content = Instance.new("Frame", dp)
content.Size = UDim2.new(1, -24, 1, -42)
content.Position = UDim2.new(0, 12, 0, 34)
content.BackgroundTransparency = 1

local layout = Instance.new("UIListLayout", content)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 6)

local function createRow(height)
    local r = Instance.new("Frame", content)
    r.Size = UDim2.new(1, 0, 0, height or 30)
    r.BackgroundColor3 = GLASS_COLOR
    r.BackgroundTransparency = 0.5
    Instance.new("UICorner", r).CornerRadius = UDim.new(0, 8)
    local str = Instance.new("UIStroke", r)
    str.Color = Color3.fromRGB(140, 90, 220)
    str.Thickness = 1.2
    return r, str
end

-- Status
local statusRow = Instance.new("Frame", content)
statusRow.Size = UDim2.new(1, 0, 0, 16)
statusRow.BackgroundTransparency = 1
local statusTxt = Instance.new("TextLabel", statusRow)
statusTxt.Size = UDim2.new(1, 0, 1, 0)
statusTxt.BackgroundTransparency = 1
statusTxt.Text = "STATUS: OFF"
statusTxt.TextColor3 = STATUS_RED
statusTxt.Font = Enum.Font.GothamBlack
statusTxt.TextSize = 11
statusTxt.TextXAlignment = Enum.TextXAlignment.Left

-- Auto Grab button
local mainRow, toggleStroke = createRow(34)
local toggleBtn = Instance.new("TextButton", mainRow)
toggleBtn.Size = UDim2.new(1, 0, 1, 0)
toggleBtn.BackgroundTransparency = 1
toggleBtn.Text = "ACTIVATE AUTO GRAB"
toggleBtn.TextColor3 = MAIN_TEXT
toggleBtn.Font = Enum.Font.GothamBlack
toggleBtn.TextSize = 11

-- Keybind row
local kbRow = createRow(28)
local kbLabel = Instance.new("TextLabel", kbRow)
kbLabel.Size = UDim2.new(0.5, 0, 1, 0)
kbLabel.Position = UDim2.new(0, 10, 0, 0)
kbLabel.BackgroundTransparency = 1
kbLabel.Text = "Keybind"
kbLabel.Font = Enum.Font.GothamBold
kbLabel.TextSize = 11
kbLabel.TextColor3 = MAIN_TEXT
kbLabel.TextXAlignment = Enum.TextXAlignment.Left

local keybindBox = Instance.new("TextButton", kbRow)
keybindBox.Size = UDim2.new(0, 72, 0, 19)
keybindBox.Position = UDim2.new(1, -82, 0.5, -9.5)
keybindBox.BackgroundColor3 = Color3.fromRGB(5, 3, 10)
keybindBox.BackgroundTransparency = 0.2
keybindBox.Text = "[ " .. CurrentKeybind.Name .. " ]"
keybindBox.TextColor3 = NEON_PURPLE
keybindBox.Font = Enum.Font.GothamBlack
keybindBox.TextSize = 10
Instance.new("UICorner", keybindBox).CornerRadius = UDim.new(0, 5)
local kbBoxStr = Instance.new("UIStroke", keybindBox)
kbBoxStr.Color = NEON_PURPLE
kbBoxStr.Thickness = 1

-- ==================== MINIMIZE ====================
minimizeBtn.MouseButton1Click:Connect(function()
    isMinimized = not isMinimized
    local h = isMinimized and MINI_H or PH
    TweenService:Create(dp, TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {Size = UDim2.new(0, PW, 0, h)}):Play()
    content.Visible = not isMinimized
    minimizeBtn.Text = isMinimized and "+" or "−"
end)

-- ==================== UI STATE ====================
local function updateUI()
    if AutoGrabEnabled then
        toggleStroke.Color = STATUS_GREEN
        toggleBtn.Text = "DEACTIVATE AUTO GRAB"
        statusTxt.Text = "STATUS: ON"
        statusTxt.TextColor3 = STATUS_GREEN
    else
        toggleStroke.Color = NEON_PURPLE
        toggleBtn.Text = "ACTIVATE AUTO GRAB"
        statusTxt.Text = "STATUS: OFF"
        statusTxt.TextColor3 = STATUS_RED
    end
    keybindBox.Text = WaitingForKeybind and "[ ... ]" or "[ " .. CurrentKeybind.Name .. " ]"
end

local function setAutoGrab(v)
    AutoGrabEnabled = v
    if v then startAutoGrab() else stopAutoGrab() end
    updateUI()
end

toggleBtn.MouseButton1Click:Connect(function()
    setAutoGrab(not AutoGrabEnabled)
end)

keybindBox.MouseButton1Click:Connect(function()
    if WaitingForKeybind then return end
    WaitingForKeybind = true
    updateUI()
end)

UserInputService.InputBegan:Connect(function(inp, gp)
    if gp then return end
    if inp.UserInputType ~= Enum.UserInputType.Keyboard then return end
    if WaitingForKeybind then
        CurrentKeybind = inp.KeyCode
        WaitingForKeybind = false
        updateUI()
        saveKeybind()
    elseif inp.KeyCode == CurrentKeybind then
        setAutoGrab(not AutoGrabEnabled)
    end
end)

updateUI()
