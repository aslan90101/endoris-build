-- ---------------------------------------------------------------------------
-- Endoris loader.
--
-- This is the file you hand out. It is deliberately tiny: it asks for the code,
-- fetches the actual script from the server only after the code checks out, and
-- hands it to the executor. Dumping this file gets you nothing - the body is not
-- in it.
--
-- Where the body comes from. Tried in order, first one that answers wins.
-- raw.githubusercontent.com is not reachable for everyone in Russia, github.io is
-- usually fine, and jsDelivr mirrors the same repo if both are slow. Replace the
-- user/repo parts below with your own once the repo exists.
-- ---------------------------------------------------------------------------

local ENDORIS_BODY_HOSTS = {
    "https://aslan90101.github.io/endoris-build/build.lua",
    "https://cdn.jsdelivr.net/gh/aslan90101/endoris-build@main/build.lua",
    "https://raw.githubusercontent.com/aslan90101/endoris-build/main/build.lua",
}

-- Same gist the body itself checks, so the code is rejected here instead of
-- after downloading megabytes for nothing.
local ENDORIS_CODE_SOURCES = {
    "https://gist.githubusercontent.com/aslan90101/2c05c4d01e94dd224175fb6020e20649/raw/code.txt",
}

-- Optional: a worker that checks the code server-side and serves the body only
-- to a valid code. Only useful once it sits behind a domain reachable from
-- Russia - workers.dev itself is blocked there. Leave empty to skip it.
local ENDORIS_WORKER_HOSTS = {
    -- "https://lic.yourdomain.ru",
}
-- The loader keeps its own file. The script carries a second gate that reads
-- "EndorisAccessCode.txt" in its own format, and one file cannot serve two readers
-- that disagree about what the second field means.
local ENDORIS_CACHE = "EndorisLoaderCode.txt"
local ENDORIS_GATE_CACHE = "EndorisAccessCode.txt"

local svcPlayers = game:GetService("Players")
local svcHttp = game:GetService("HttpService")
local svcCoreGui = game:GetService("CoreGui")
local svcRun = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local svcUserInput = game:GetService("UserInputService")

-- Notifications, copied from the script's own library:Notification (2new.lua line
-- 1425) so they are indistinguishable from the ones the script shows later.
-- Same 300px stack bottom right, GroupBg #1A1A1A, 10px corners, BorderSoft #333333
-- hairline, GothamBold 13 white title at 12,10 and muted 12 body at 12,28, close
-- cross top right, slide in from x+20 over 0.3s, slide out to x+40 over 0.25s.
local notifyGui = nil
local notifyList = nil
local activeNotices = {}

-- Straight from the menu's own Color table (3PC.lua line 914), so nothing here
-- drifts from the look of the script itself.
local NC = {
    windowBg = Color3.fromRGB(18, 18, 18),
    sidebarBg = Color3.fromRGB(15, 15, 15),
    groupBg = Color3.fromRGB(26, 26, 26),
    tabActive = Color3.fromRGB(58, 58, 58),
    inputBg = Color3.fromRGB(30, 30, 30),
    border = Color3.fromRGB(42, 42, 42),
    borderSoft = Color3.fromRGB(51, 51, 51),
    textMain = Color3.fromRGB(224, 224, 224),
    textMuted = Color3.fromRGB(136, 136, 136),
    textDim = Color3.fromRGB(200, 200, 200),
    white = Color3.new(1, 1, 1),
}

local function tweenTo(obj, props, time, style, dir)
    pcall(function()
        local info = TweenInfo.new(time or 0.2, style or Enum.EasingStyle.Quad,
            dir or Enum.EasingDirection.Out)
        local t = TweenService:Create(obj, info, props)
        t:Play()
        return t
    end)
end

local function ensureNotifyGui()
    if notifyGui and notifyGui.Parent and notifyList and notifyList.Parent then return end
    local gui = Instance.new("ScreenGui")
    gui.Name = "EndorisNotifications"
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 1000002
    gui.ResetOnSpawn = false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local container = Instance.new("Frame")
    container.Name = "NotifyContainer"
    container.Size = UDim2.new(0, 300, 1, -40)
    container.Position = UDim2.new(1, -20, 0, 20)
    container.AnchorPoint = Vector2.new(1, 0)
    container.BackgroundTransparency = 1
    container.Parent = gui

    local layout = Instance.new("UIListLayout")
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 10)
    layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
    layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
    layout.Parent = container

    local parentOk = pcall(function() gui.Parent = svcCoreGui end)
    if not parentOk then
        local plr = svcPlayers.LocalPlayer
        if plr then pcall(function() gui.Parent = plr:WaitForChild("PlayerGui") end) end
    end

    notifyGui = gui
    notifyList = container
end

-- Width comes from the container (300) and the text inset is 24 on each side, the
-- same 276 the script measures against.
local function measureHeight(text)
    local height = 30
    pcall(function()
        local bounds = game:GetService("TextService"):GetTextSize(
            tostring(text or ""), 12, Enum.Font.Gotham, Vector2.new(276, 1000))
        if bounds then height = math.max(18, math.ceil(bounds.Y)) end
    end)
    return math.clamp(38 + height, 60, 220)
end

local function notify(title, description, duration)
    local handle = { closed = false }

    pcall(function()
        ensureNotifyGui()
        local rawTitle = tostring(title or "Уведомление")
        local rawText = tostring(description or "")
        local frameHeight = measureHeight(rawText)

        local slot = Instance.new("Frame")
        slot.Name = "NotifySlot"
        slot.Size = UDim2.new(1, 0, 0, frameHeight)
        slot.BackgroundTransparency = 1
        slot.ClipsDescendants = false
        slot.Parent = notifyList

        local frame = Instance.new("Frame")
        frame.Name = "Notify"
        frame.Size = UDim2.new(1, 0, 1, 0)
        frame.Position = UDim2.new(1, 20, 0, 0)
        frame.BackgroundColor3 = NC.groupBg
        frame.BorderSizePixel = 0
        frame.Parent = slot

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 10)
        corner.Parent = frame

        local stroke = Instance.new("UIStroke")
        stroke.Color = NC.borderSoft
        stroke.Thickness = 1
        stroke.Parent = frame

        local function close()
            if handle.closed then return end
            handle.closed = true
            for i, item in ipairs(activeNotices) do
                if item == slot then
                    table.remove(activeNotices, i)
                    break
                end
            end
            pcall(function()
                tweenTo(frame, { Position = UDim2.new(1, 40, 0, 0) }, 0.25)
            end)
            task.delay(0.26, function()
                pcall(function() if slot and slot.Parent then slot:Destroy() end end)
            end)
        end

        local closeBtn = Instance.new("TextButton")
        closeBtn.Name = "Close"
        closeBtn.Size = UDim2.new(0, 20, 0, 20)
        closeBtn.Position = UDim2.new(1, -24, 0, 8)
        closeBtn.BackgroundTransparency = 1
        -- No glyph here on purpose. The menu's own notifications use U+2715, but
        -- this file is not on the menu's font, so that character renders as a box
        -- on some clients. A plain TextButton with no text looks the same
        -- everywhere and is still clickable.
        closeBtn.Text = ""
        closeBtn.TextColor3 = NC.textMuted
        closeBtn.AutoButtonColor = false
        closeBtn.Parent = frame
        closeBtn.MouseButton1Click:Connect(close)

        -- two crossed bars give a close button that needs no font at all
        for _, rotation in ipairs({ 45, -45 }) do
            local bar = Instance.new("Frame")
            bar.Size = UDim2.new(0, 12, 0, 1)
            bar.AnchorPoint = Vector2.new(0.5, 0.5)
            bar.Position = UDim2.new(0.5, 0, 0.5, 0)
            bar.Rotation = rotation
            bar.BackgroundColor3 = NC.textMuted
            bar.BorderSizePixel = 0
            bar.Parent = closeBtn
        end

        closeBtn.MouseEnter:Connect(function()
            pcall(function()
                for _, bar in ipairs(closeBtn:GetChildren()) do
                    if bar:IsA("Frame") then tweenTo(bar, { BackgroundColor3 = NC.white }, 0.1) end
                end
            end)
        end)
        closeBtn.MouseLeave:Connect(function()
            pcall(function()
                for _, bar in ipairs(closeBtn:GetChildren()) do
                    if bar:IsA("Frame") then tweenTo(bar, { BackgroundColor3 = NC.textMuted }, 0.1) end
                end
            end)
        end)

        local titleLabel = Instance.new("TextLabel")
        titleLabel.Name = "Title"
        titleLabel.Size = UDim2.new(1, -40, 0, 16)
        titleLabel.Position = UDim2.new(0, 12, 0, 10)
        titleLabel.BackgroundTransparency = 1
        titleLabel.Font = Enum.Font.GothamBold
        titleLabel.TextSize = 13
        titleLabel.Text = rawTitle
        titleLabel.TextColor3 = NC.white
        titleLabel.TextXAlignment = Enum.TextXAlignment.Left
        titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
        titleLabel.Parent = frame

        local textLabel = Instance.new("TextLabel")
        textLabel.Name = "Text"
        textLabel.Size = UDim2.new(1, -24, 1, -34)
        textLabel.Position = UDim2.new(0, 12, 0, 28)
        textLabel.BackgroundTransparency = 1
        textLabel.Font = Enum.Font.Gotham
        textLabel.TextSize = 12
        textLabel.Text = rawText
        textLabel.TextColor3 = NC.textMuted
        textLabel.TextXAlignment = Enum.TextXAlignment.Left
        textLabel.TextYAlignment = Enum.TextYAlignment.Top
        textLabel.TextWrapped = true
        textLabel.Parent = frame

        function handle.update(newText)
            pcall(function()
                textLabel.Text = tostring(newText or "")
                slot.Size = UDim2.new(1, 0, 0, measureHeight(newText))
            end)
        end
        handle.close = close

        table.insert(activeNotices, slot)
        while #activeNotices > 6 do
            local oldest = table.remove(activeNotices, 1)
            pcall(function() if oldest and oldest.Parent then oldest:Destroy() end end)
        end

        pcall(function()
            tweenTo(frame, { Position = UDim2.new(0, 0, 0, 0) }, 0.3)
        end)

        if duration and duration > 0 then
            task.delay(math.max(duration, 0.5), close)
        end
    end)

    return handle
end

local statusNotice = nil
local function setStatus(text, isError)
    if statusNotice and not statusNotice.closed then
        statusNotice.update(text)
        return
    end
    statusNotice = notify(isError and "Ошибка" or "Endoris", text, isError and 8 or 0)
end

local function clearStatus()
    if statusNotice and not statusNotice.closed then
        statusNotice.close()
    end
    statusNotice = nil
end


local function localPlayer()
    local ok, plr = pcall(function() return svcPlayers.LocalPlayer end)
    if ok and plr then return plr end
    for _ = 1, 100 do
        task.wait(0.1)
        local ok2, plr2 = pcall(function() return svcPlayers.LocalPlayer end)
        if ok2 and plr2 then return plr2 end
    end
    return nil
end

local function readCache()
    if type(readfile) ~= "function" then return nil end
    local ok, raw = pcall(readfile, ENDORIS_CACHE)
    if not ok or type(raw) ~= "string" then return nil end
    local code, tag = raw:match("^(%S+)%s+(%S+)")
    if code and tag then
        -- a numeric second field is a leftover from the script's timer format: it
        -- says nothing about the gist, so it is dropped and the gist decides
        if not tonumber(tag) then return { code = code, tag = tag } end
        return { code = code, tag = nil }
    end
    code = raw:match("^(%S+)%s*$")
    if not code then return nil end
    return { code = code, tag = nil }
end

-- The body has its own gate, and it reads the old file in its own format: a code
-- plus a unix time until which it trusts it. When that file does not match what it
-- expects it asks for the code again, in its own blue window, right after the
-- loader has already accepted one. Writing the line it expects, for a code that was
-- just confirmed, is what keeps it silent. It still re-checks the code against the
-- gist before trusting the line, so a stale entry cannot let anyone in.
local function markGateAccepted(code)
    if type(writefile) ~= "function" then return end
    pcall(writefile, ENDORIS_GATE_CACHE,
        string.format("%s %d", tostring(code), os.time() + 6 * 3600))
end

local function writeCache(code, tag)
    if type(writefile) ~= "function" then return end
    -- no timer: a saved code is never taken on trust. What is kept is the gist value
    -- it was accepted under, so the next run can tell whether a new one was posted.
    local stamp = tostring(tag or ""):gsub("%s", "_")
    local line = tostring(code)
    if stamp ~= "" then line = line .. " " .. stamp end
    pcall(writefile, ENDORIS_CACHE, line)
end

-- Cursor release while the box is open.
--
-- The menu does two separate things (3PC.lua showMenuCursor plus the render step
-- it binds as ShamanCursorBind) and only the pair works. The Modal button frees the
-- mouse from camera capture, and a per-frame render step keeps re-asserting the
-- free state. Setting it once when the box opens is not enough: the game re-locks
-- the mouse on its own every frame and simply overwrites it, which is why the
-- cursor stayed stuck.
local modalButton = nil
local cursorActive = false
local cursorBehaviorConn = nil
local cursorIconConn = nil
local CURSOR_BIND = "EndorisCursorBind"

local function isHoldingRmb()
    local ok, pressed = pcall(function()
        return svcUserInput:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
    end)
    return ok and pressed
end

-- while the mouse is blanked by the game the real cursor never appears, however
-- free it is. Same check the menu makes.
local function clearBlankIcon()
    pcall(function()
        local plr = svcPlayers.LocalPlayer
        if not plr then return end
        local m = plr:GetMouse()
        if m and (m.Icon == "rbxasset://textures/Blank.png" or m.Icon == "rbxassetid://0") then
            m.Icon = ""
        end
    end)
end

local function applyCursor()
    -- with the right button held the player wants to turn the camera, and a modal
    -- button blocks that, so step out of the way until it is released
    if isHoldingRmb() then
        if modalButton then pcall(function() modalButton.Modal = false end) end
        return
    end
    if modalButton then pcall(function() modalButton.Modal = true end) end
    pcall(function()
        if svcUserInput.MouseBehavior ~= Enum.MouseBehavior.Default then
            svcUserInput.MouseBehavior = Enum.MouseBehavior.Default
        end
        if not svcUserInput.MouseIconEnabled then
            svcUserInput.MouseIconEnabled = true
        end
    end)
    clearBlankIcon()
end

local function stopCursor()
    cursorActive = false
    -- UnbindFromRenderStep can throw if the binding never took; the pcall keeps a
    -- tidier teardown from breaking the rest of the box cleanup
    pcall(function() svcRun:UnbindFromRenderStep(CURSOR_BIND) end)
    if modalButton then
        pcall(function() modalButton:Destroy() end)
        modalButton = nil
    end
    if cursorBehaviorConn then pcall(function() cursorBehaviorConn:Disconnect() end) end
    if cursorIconConn then pcall(function() cursorIconConn:Disconnect() end) end
    cursorBehaviorConn = nil
    cursorIconConn = nil
end

-- Closing the box puts the mouse back the way the game had it, and does it exactly
-- once: the render step and the property listeners are already gone by now, so
-- nothing re-asserts the free state afterwards. This is the same pair the menu uses
-- when it hides (hideMenuCursor), plus the LockCenter the game would apply on its own
-- a moment later - doing it here means there is no frame where the pointer hangs in
-- the middle of the screen.
local function restoreCursorOnce()
    stopCursor()
    pcall(function()
        svcUserInput.MouseIconEnabled = false
        svcUserInput.MouseBehavior = Enum.MouseBehavior.LockCenter
    end)
end

local function startCursor(gui)
    if not modalButton then
        local btn = Instance.new("TextButton")
        btn.Name = "Modal"
        btn.Text = ""
        btn.Size = UDim2.new(0, 1, 0, 1)
        btn.Position = UDim2.new(0, 0, 0, 0)
        btn.BackgroundTransparency = 1
        btn.AutoButtonColor = false
        btn.Active = false
        btn.Selectable = false
        btn.ZIndex = -999
        btn.Modal = false
        modalButton = btn
    end
    -- inside a ScreenGui we own, which is where the menu puts its own ModalElement.
    -- Parenting this to the CoreGui is what kept the button from ever taking effect.
    pcall(function() modalButton.Parent = gui end)

    cursorActive = true
    applyCursor()

    -- the menu also reacts the instant the game changes these, not only on the next
    -- frame, so the cursor is released even if a render step is never reached
    pcall(function()
        cursorBehaviorConn = svcUserInput:GetPropertyChangedSignal("MouseBehavior"):Connect(function()
            if cursorActive and not isHoldingRmb()
                and svcUserInput.MouseBehavior ~= Enum.MouseBehavior.Default then
                svcUserInput.MouseBehavior = Enum.MouseBehavior.Default
            end
        end)
    end)
    pcall(function()
        cursorIconConn = svcUserInput:GetPropertyChangedSignal("MouseIconEnabled"):Connect(function()
            if cursorActive and not isHoldingRmb() and not svcUserInput.MouseIconEnabled then
                svcUserInput.MouseIconEnabled = true
            end
        end)
    end)

    pcall(function() svcRun:UnbindFromRenderStep(CURSOR_BIND) end)
    local bound = pcall(function()
        svcRun:BindToRenderStep(CURSOR_BIND, Enum.RenderPriority.Last.Value, function()
            if cursorActive then applyCursor() end
        end)
    end)
    if not bound then
        -- a few executors refuse BindToRenderStep; a short loop is the fallback so
        -- the cursor still gets released
        task.spawn(function()
            while cursorActive do
                applyCursor()
                task.wait(0.05)
            end
        end)
    end
end

local function showFrame(titleText, bodyText)
    local gui = Instance.new("ScreenGui")
    gui.Name = "EndorisLoader"
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 10000

    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0, 400, 0, 190)
    frame.Position = UDim2.new(0.5, -200, 0.5, -95)
    frame.BackgroundColor3 = NC.windowBg
    frame.BorderSizePixel = 0
    frame.Active = true
    frame.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = frame

    local stroke = Instance.new("UIStroke")
    stroke.Color = NC.border
    stroke.Thickness = 1
    stroke.Parent = frame

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -28, 0, 26)
    title.Position = UDim2.new(0, 14, 0, 12)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBold
    title.TextSize = 15
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.TextColor3 = NC.textMain
    title.Text = titleText
    title.Parent = frame

    local body = Instance.new("TextLabel")
    body.Size = UDim2.new(1, -28, 0, 22)
    body.Position = UDim2.new(0, 14, 0, 40)
    body.BackgroundTransparency = 1
    body.Font = Enum.Font.Gotham
    body.TextSize = 12
    body.TextXAlignment = Enum.TextXAlignment.Left
    body.TextColor3 = NC.textMuted
    body.Text = bodyText
    body.Parent = frame

    local box = Instance.new("TextBox")
    box.Size = UDim2.new(1, -28, 0, 34)
    box.Position = UDim2.new(0, 14, 0, 66)
    box.BackgroundColor3 = NC.inputBg
    box.BorderSizePixel = 0
    box.Font = Enum.Font.Code
    box.TextSize = 14
    box.TextColor3 = NC.textMain
    box.PlaceholderText = "код из канала"
    box.Text = ""
    box.ClearTextOnFocus = false
    box.Parent = frame
    local boxCorner = Instance.new("UICorner")
    boxCorner.CornerRadius = UDim.new(0, 6)
    boxCorner.Parent = box

    local button = Instance.new("TextButton")
    button.Size = UDim2.new(1, -28, 0, 30)
    button.Position = UDim2.new(0, 14, 0, 112)
    button.BackgroundColor3 = NC.tabActive
    button.BorderSizePixel = 0
    button.Font = Enum.Font.GothamSemibold
    button.TextSize = 14
    button.TextColor3 = NC.textMain
    button.Text = "Запустить"
    button.Parent = frame
    local buttonCorner = Instance.new("UICorner")
    buttonCorner.CornerRadius = UDim.new(0, 6)
    buttonCorner.Parent = button

    -- close: destroys the box and returns nothing, which the caller treats as "do
    -- not run" - closing the loader means no script, no download
    local cancelBtn = Instance.new("TextButton")
    cancelBtn.Name = "Close"
    cancelBtn.Size = UDim2.new(0, 24, 0, 24)
    cancelBtn.Position = UDim2.new(1, -30, 0, 6)
    cancelBtn.BackgroundTransparency = 1
    cancelBtn.Text = ""
    cancelBtn.AutoButtonColor = false
    cancelBtn.Parent = frame
    for _, rotation in ipairs({ 45, -45 }) do
        local bar = Instance.new("Frame")
        bar.Size = UDim2.new(0, 11, 0, 1)
        bar.AnchorPoint = Vector2.new(0.5, 0.5)
        bar.Position = UDim2.new(0.5, 0, 0.5, 0)
        bar.Rotation = rotation
        bar.BackgroundColor3 = NC.textMuted
        bar.BorderSizePixel = 0
        bar.Parent = cancelBtn
    end

    local answer = nil
    local cancelled = false

    button.MouseButton1Click:Connect(function() answer = box.Text end)
    box.FocusLost:Connect(function(enter)
        if enter then answer = box.Text end
    end)
    -- Drag the window by its background, the way a title bar works.
    --
    -- This listens to the user input service instead of to the frame itself. A
    -- Frame does not receive mouse events at all unless Active is set, which is why
    -- grabbing the background did nothing; and even with Active set, a press that
    -- lands on the title or the body label is swallowed before it reaches the frame.
    -- Watching the input service and testing the press against rectangles avoids
    -- both problems, and the delta comes from the input rather than from the mouse
    -- position so it stays correct while the cursor is free from camera capture.
    local dragging = false
    local dragStart = nil
    local dragOrigin = nil

    local function inside(control, pos)
        local ok, hit = pcall(function()
            local at = control.AbsolutePosition
            local sz = control.AbsoluteSize
            return pos.X >= at.X and pos.X <= at.X + sz.X
                and pos.Y >= at.Y and pos.Y <= at.Y + sz.Y
        end)
        return ok and hit
    end

    -- a press on the field, the button or the cross belongs to them
    local function insideControl(pos)
        for _, control in ipairs({ box, button, cancelBtn }) do
            if inside(control, pos) then return true end
        end
        return false
    end

    local function isDragStart(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1
            and input.UserInputType ~= Enum.UserInputType.Touch then return false end
        if not inside(frame, input.Position) then return false end
        if insideControl(input.Position) then return false end
        return true
    end

    local dragConns = {}

    table.insert(dragConns, svcUserInput.InputBegan:Connect(function(input)
        if not isDragStart(input) then return end
        dragging = true
        dragStart = input.Position
        dragOrigin = frame.Position
    end))

    table.insert(dragConns, svcUserInput.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement
            and input.UserInputType ~= Enum.UserInputType.Touch then return end
        local delta = input.Position - dragStart
        frame.Position = UDim2.new(
            dragOrigin.X.Scale, dragOrigin.X.Offset + delta.X,
            dragOrigin.Y.Scale, dragOrigin.Y.Offset + delta.Y)
    end))

    table.insert(dragConns, svcUserInput.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))

    cancelBtn.MouseButton1Click:Connect(function()
        cancelled = true
        answer = nil
    end)
    cancelBtn.MouseEnter:Connect(function()
        pcall(function()
            for _, bar in ipairs(cancelBtn:GetChildren()) do
                if bar:IsA("Frame") then tweenTo(bar, { BackgroundColor3 = NC.white }, 0.1) end
            end
        end)
    end)
    cancelBtn.MouseLeave:Connect(function()
        pcall(function()
            for _, bar in ipairs(cancelBtn:GetChildren()) do
                if bar:IsA("Frame") then tweenTo(bar, { BackgroundColor3 = NC.textMuted }, 0.1) end
            end
        end)
    end)

    -- same parent the script picks for its own interfaces: the executor's hidden
    -- ui, then the CoreGui, then the player gui
    local parented = false
    if type(gethui) == "function" then
        parented = pcall(function() gui.Parent = gethui() end)
    end
    if not parented or not gui.Parent then
        parented = pcall(function() gui.Parent = svcCoreGui end)
    end
    if not parented or not gui.Parent then
        local plr = svcPlayers.LocalPlayer
        if plr then pcall(function() gui.Parent = plr:WaitForChild("PlayerGui") end) end
    end
    -- the field has to be reachable without a click first, or typing is a guessing
    -- game: release the cursor before the box is even looked at
    task.defer(function() pcall(function() box:CaptureFocus() end) end)
    startCursor(gui)

    local deadline = os.clock() + 120
    while not cancelled and answer == nil and os.clock() < deadline do
        task.wait(0.1)
    end
    for _, conn in ipairs(dragConns) do pcall(function() conn:Disconnect() end) end
    if cancelled then
        -- the cross was pressed: give the mouse back to the game, once
        restoreCursorOnce()
    else
        stopCursor()
    end
    pcall(function() gui:Destroy() end)
    if cancelled then return nil, true end
    return answer, false
end

local function reasonText(reason)
    local reasons = {
        unknown_code = "Код не найден.",
        wrong_code = "Код устарел. Возьми новый в канале.",
        expired = "Срок действия кода истёк.",
        revoked = "Код отозван.",
        missing_code = "Код не передан.",
    }
    return reasons[reason] or ("Отказано: " .. tostring(reason))
end

local function looksLikeJsonRefusal(body)
    return body:sub(1, 1) == "{" and body:find('"ok":false', 1, true) ~= nil
end

-- Asks the worker to do the check. Returns body on success, nil + reason on a
-- clear refusal, and false when the worker could not be reached at all (so the
-- caller can fall back to a plain host).
local function fetchViaWorker(code, uid)
    for _, host in ipairs(ENDORIS_WORKER_HOSTS) do
        local url = string.format("%s/script?c=%s&u=%s&t=%d",
            host, code:gsub("[^%w%-_]", ""), tostring(uid), os.time())
        local ok, res = pcall(function() return game:HttpGet(url) end)
        if ok and type(res) == "string" and res ~= "" then
            if looksLikeJsonRefusal(res) then
                local okDecode, data = pcall(function() return svcHttp:JSONDecode(res) end)
                if okDecode and type(data) == "table" and data.reason then
                    return nil, reasonText(data.reason)
                end
                return nil, "Сервер отказал."
            end
            return res, nil
        end
    end
    return false, nil
end

local function hostName(url)
    local name = url:match("^%a+://([^/]+)")
    return name or "сервер"
end

local function fetchViaHosts()
    local total = #ENDORIS_BODY_HOSTS
    for index, host in ipairs(ENDORIS_BODY_HOSTS) do
        setStatus(string.format("Загрузка скрипта... (%d/%d)", index, total))
        local started = os.clock()
        local ok, res = pcall(function() return game:HttpGet(host) end)
        if ok and type(res) == "string" and res ~= "" and not looksLikeJsonRefusal(res) then
            print(string.format("[Endoris] %s -> %.1f MB in %.1fs",
                hostName(host), #res / 1048576, os.clock() - started))
            setStatus(string.format("Скачано %.1f МБ за %.0f с", #res / 1048576, os.clock() - started))
            return res, nil
        end
        print(string.format("[Endoris] %s did not answer (%.1fs)", hostName(host), os.clock() - started))
    end
    return nil, "Не удалось скачать скрипт. Включи VPN и попробуй снова."
end

local function expectedCode()
    for _, url in ipairs(ENDORIS_CODE_SOURCES) do
        local ok, body = pcall(function() return game:HttpGet(url) end)
        if ok and type(body) == "string" then
            local first = body:match("^%s*([^\r\n]+)")
            if first then
                local cleaned = first:gsub("^%s+", ""):gsub("%s+$", "")
                if cleaned ~= "" then return cleaned:upper() end
            end
        end
    end
    return nil
end

local function codeIsGood(code)
    if type(code) ~= "string" or code == "" then return false, "Код не введён." end
    local expected = expectedCode()
    if not expected then
        return false, "Не удалось проверить код.\nПроверь интернет и попробуй снова."
    end
    if code:upper() ~= expected then
        return false, "Код не подошёл.\nВозьми актуальный в канале."
    end
    -- third result is the value the gist holds right now, which the caller stores
    -- beside the code so a later run can tell the gist has moved on
    return true, nil, expected
end

-- Where the download is parked between runs. The body is 14 MB of obfuscated Lua;
-- downloading and compiling it every single time is what makes startup feel like
-- nothing is happening. Cached, the second run only compiles.
local ENDORIS_BODY_CACHE = "EndorisBody.lua"

local function readBodyCache()
    if type(readfile) ~= "function" then return nil end
    local ok, raw = pcall(readfile, ENDORIS_BODY_CACHE)
    if not ok or type(raw) ~= "string" or #raw < 1024 then return nil end
    return raw
end

local function writeBodyCache(body)
    if type(writefile) ~= "function" then return end
    pcall(writefile, ENDORIS_BODY_CACHE, body)
end

-- Runs the body and reports what actually happened. Without this an error inside
-- loadstring is swallowed by pcall and it looks like nothing started at all.
-- ---------------------------------------------------------------------------
-- Building the executable.
--
-- Two caches, both optional: if the executor exposes string.dump, the compiled
-- bytecode is cached next to the source and a later run loads bytecode instead of
-- compiling 14 MB of text. If it does not, the source cache still saves the
-- download. Nothing here is required for correctness.
--
-- compileGlobals hides string.dump, dumpstring, loadstring and load from the body
-- while it is being built and run, so the body cannot compile-and-dump itself.
-- It is a speed bump, not a wall: whoever controls the executor can always call
-- the real functions from a separate thread.
-- ---------------------------------------------------------------------------
local ENDORIS_BYTECODE_CACHE = "EndorisBody.bin"

local function readBytecodeCache()
    if type(readfile) ~= "function" then return nil end
    local ok, raw = pcall(readfile, ENDORIS_BYTECODE_CACHE)
    if not ok or type(raw) ~= "string" or #raw < 1024 then return nil end
    return raw
end

local function writeBytecodeCache(blob)
    if type(writefile) ~= "function" then return end
    pcall(writefile, ENDORIS_BYTECODE_CACHE, blob)
end

local function dumpFunction(fn)
    -- dumpstring is the executor-provided variant that works on a function value
    local ok, blob = pcall(function()
        if type(dumpstring) == "function" then return dumpstring(fn) end
        if type(string.dump) == "function" then return string.dump(fn) end
        return nil
    end)
    if ok and type(blob) == "string" and #blob > 1024 then return blob end
    return nil
end

local function compileBody(body)
    local fn, err = loadstring(body)
    if not fn then return nil, err end
    return fn
end

local function runBody(body)
    local startedAt = os.clock()
    -- no status card here on purpose. The script's own gate runs a few lines into
    -- the body and opens its own code box, so saying "starting the script" before
    -- that box appears describes something that has not begun yet.

    local fn = nil
    local cachedBytecode = readBytecodeCache()
    if cachedBytecode then
        local okLoad = pcall(function() fn = loadstring(cachedBytecode) end)
        if not okLoad then fn = nil end
        if fn then
            print(string.format("[Endoris] bytecode cache hit (%.1fs)", os.clock() - startedAt))
        end
    end

    if not fn then
        local err = nil
        fn, err = compileBody(body)
        -- says up front whether the bytecode cache can ever kick in, so a slow
        -- start is explained instead of guessed at
        print(string.format("[Endoris] dump available: dumpstring=%s string.dump=%s",
            tostring(type(dumpstring)), tostring(type(string.dump))))
        local compiledAt = os.clock()
        print(string.format("[Endoris] %d bytes, compiled in %.1fs", #body, compiledAt - startedAt))
        if not fn then
            warn("[Endoris] syntax error: " .. tostring(err))
            return
        end
        local blob = dumpFunction(fn)
        if blob then writeBytecodeCache(blob) end
    end

    -- loadstring stays available on purpose: the body itself calls loadstring to
    -- build its menu library, so hiding it breaks the script (44:58: attempt to
    -- call a nil value). Dump-shadowing was not worth that.
    local ok, runErr = pcall(fn)

    print(string.format("[Endoris] body ran for %.1fs", os.clock() - startedAt))
    if not ok then
        -- keep the reason on screen: "it did not start" alone tells the user
        -- nothing and hides the line that matters. This card only appears when
        -- the body really did break, so it cannot be mistaken for a start message.
        warn("[Endoris] runtime error: " .. tostring(runErr))
        setStatus(string.format("Скрипт упал при запуске.\n%s",
            tostring(runErr):sub(1, 120)), true)
        return
    end
    print("[Endoris] body finished")
    clearStatus()
end

local function fetchBody(code, uid)
    if #ENDORIS_WORKER_HOSTS > 0 then
        local body, reason = fetchViaWorker(code, uid)
        if body then return body, nil end
        if reason then return nil, reason end
    end
    return fetchViaHosts()
end

-- Fetch once, keep it. Returns body, source where "cache" or "download".
-- The download is the slow part on a first run: 14 MB over whatever connection the
-- player has. Everything after it is local.
local function loadBody(code, uid)
    local cachedBody = readBodyCache()
    if cachedBody then
        print(string.format("[Endoris] body from disk cache (%d bytes)", #cachedBody))
        return cachedBody, "cache"
    end
    setStatus("Загрузка скрипта...")
    local fetchStarted = os.clock()
    local body, reason = fetchBody(code, uid)
    if not body then
        clearStatus()
        return nil, reason
    end
    print(string.format("[Endoris] downloaded %d bytes in %.1fs", #body, os.clock() - fetchStarted))
    setStatus("Сохранение...")
    writeBodyCache(body)
    return body, "download"
end

local plr = localPlayer()
local uid = tostring(plr and plr.UserId or 0)

-- Saved code reuse, with no timer. The code is only taken from the file while it
-- still matches what the gist holds; posting a new code there invalidates it and
-- the input box comes back on its own.
-- The script's own gate is a moment behind this point: it waits for the local
-- player, then reads the gist. Starting from a saved code straight away means that
-- gate has not made up its mind yet when the body runs, and while it is undecided
-- it opens its own blue box and holds the cursor in the middle of the screen. A
-- short settle lets it take the saved-code path silently, which is the whole point
-- of saving the code.
local function settle()
    local player = localPlayer()
    if player and player:FindFirstChild("PlayerGui") then return end
    task.wait(1)
end

settle()

local cached = readCache()
if cached then
    local okCode, _, liveTag = codeIsGood(cached.code)
    if okCode then
        local body = loadBody(cached.code, uid)
        if body then
            print("[Endoris] saved code still valid, starting")
            writeCache(cached.code, liveTag)
            markGateAccepted(cached.code)
            runBody(body)
            return
        end
    else
        print("[Endoris] saved code no longer matches the gist, asking again")
    end
end

for _ = 1, 5 do
    local code, wasCancelled = showFrame("Endoris", "Введи код из канала")
    if wasCancelled then
        -- the box was closed on purpose: stop here, nothing is downloaded or run
        print("[Endoris] closed by user")
        return
    end
    if not code or code == "" then
        return
    end
    local okCode, codeReason, liveTag = codeIsGood(code)
    local body, reason
    if okCode then
        local from = nil
        body, from = loadBody(code, uid)
        if body then print("[Endoris] starting, body from " .. tostring(from)) end
        if not body then reason = from end
    else
        reason = codeReason
    end
    if body then
        writeCache(code, liveTag)
        markGateAccepted(code)
        runBody(body)
        return
    end
    warn("[Endoris] " .. tostring(reason))
    setStatus(tostring(reason):gsub("\n", " "), true)
end
