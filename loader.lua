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
local ENDORIS_CACHE = "EndorisAccessCode.txt"

local svcPlayers = game:GetService("Players")
local svcHttp = game:GetService("HttpService")
local svcCoreGui = game:GetService("CoreGui")
local svcRun = game:GetService("RunService")

-- Bottom right, in a rounded card, with a moving dots animation. The first run has
-- to download 14 MB before anything appears, and without something visible people
-- assume the script is broken and close it.
local statusGui = nil
local statusLabel = nil
local statusDots = nil
local statusBusy = false

local function ensureStatusCard()
    if statusGui and statusGui.Parent then return end
    local gui = Instance.new("ScreenGui")
    gui.Name = "EndorisStatus"
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 10001
    gui.ResetOnSpawn = false

    local card = Instance.new("Frame")
    card.Name = "Card"
    card.AnchorPoint = Vector2.new(1, 1)
    card.Position = UDim2.new(1, -18, 1, -18)
    card.Size = UDim2.new(0, 300, 0, 56)
    card.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
    card.BackgroundTransparency = 0.08
    card.BorderSizePixel = 0
    card.Parent = gui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 12)
    corner.Parent = card

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(60, 60, 72)
    stroke.Thickness = 1
    stroke.Transparency = 0.4
    stroke.Parent = card

    local title = Instance.new("TextLabel")
    title.Name = "Title"
    title.Size = UDim2.new(1, -24, 0, 18)
    title.Position = UDim2.new(0, 12, 0, 9)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBold
    title.TextSize = 12
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.TextColor3 = Color3.fromRGB(140, 190, 255)
    title.Text = "ENDORIS"
    title.Parent = card

    local label = Instance.new("TextLabel")
    label.Name = "Text"
    label.Size = UDim2.new(1, -24, 0, 18)
    label.Position = UDim2.new(0, 12, 0, 28)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.Gotham
    label.TextSize = 12
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextColor3 = Color3.fromRGB(205, 205, 215)
    label.Text = ""
    label.Parent = card

    local parentOk = pcall(function() gui.Parent = svcCoreGui end)
    if not parentOk then
        local plr = svcPlayers.LocalPlayer
        if plr then pcall(function() gui.Parent = plr:WaitForChild("PlayerGui") end) end
    end

    statusGui = gui
    statusLabel = label
end

-- animates the trailing dots so the card never looks frozen
local function startDots()
    if statusBusy then return end
    statusBusy = true
    task.spawn(function()
        local frames = { "", ".", "..", "..." }
        local i = 1
        while statusBusy do
            if statusLabel and statusLabel.Parent then
                local base = statusLabel:GetAttribute("Base") or statusLabel.Text
                statusLabel.Text = tostring(base) .. frames[i]
            end
            i = (i % #frames) + 1
            task.wait(0.45)
        end
    end)
end

local function setStatus(text)
    pcall(function()
        ensureStatusCard()
        statusLabel:SetAttribute("Base", tostring(text))
        statusLabel.Text = tostring(text)
        startDots()
    end)
end

local function clearStatus()
    statusBusy = false
    pcall(function()
        if statusGui and statusGui.Parent then statusGui:Destroy() end
        statusGui = nil
        statusLabel = nil
    end)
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
    local code, until_ = raw:match("^(%S+)%s+(%d+)")
    if not code or not until_ then return nil end
    return { code = code, until_ = tonumber(until_) }
end

local function writeCache(code)
    if type(writefile) ~= "function" then return end
    pcall(writefile, ENDORIS_CACHE, string.format("%s %d", code, os.time() + 6 * 3600))
end

local function showFrame(titleText, bodyText)
    local gui = Instance.new("ScreenGui")
    gui.Name = "EndorisLoader"
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 10000

    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0, 400, 0, 190)
    frame.Position = UDim2.new(0.5, -200, 0.5, -95)
    frame.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
    frame.BorderSizePixel = 0
    frame.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = frame

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -28, 0, 26)
    title.Position = UDim2.new(0, 14, 0, 12)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBold
    title.TextSize = 15
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.TextColor3 = Color3.fromRGB(235, 235, 240)
    title.Text = titleText
    title.Parent = frame

    local body = Instance.new("TextLabel")
    body.Size = UDim2.new(1, -28, 0, 22)
    body.Position = UDim2.new(0, 14, 0, 40)
    body.BackgroundTransparency = 1
    body.Font = Enum.Font.Gotham
    body.TextSize = 12
    body.TextXAlignment = Enum.TextXAlignment.Left
    body.TextColor3 = Color3.fromRGB(150, 150, 160)
    body.Text = bodyText
    body.Parent = frame

    local box = Instance.new("TextBox")
    box.Size = UDim2.new(1, -28, 0, 34)
    box.Position = UDim2.new(0, 14, 0, 66)
    box.BackgroundColor3 = Color3.fromRGB(30, 30, 36)
    box.BorderSizePixel = 0
    box.Font = Enum.Font.Code
    box.TextSize = 14
    box.TextColor3 = Color3.fromRGB(235, 235, 240)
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
    button.BackgroundColor3 = Color3.fromRGB(58, 110, 200)
    button.BorderSizePixel = 0
    button.Font = Enum.Font.GothamSemibold
    button.TextSize = 14
    button.TextColor3 = Color3.fromRGB(255, 255, 255)
    button.Text = "Запустить"
    button.Parent = frame
    local buttonCorner = Instance.new("UICorner")
    buttonCorner.CornerRadius = UDim.new(0, 6)
    buttonCorner.Parent = button

    local answer = nil
    button.MouseButton1Click:Connect(function() answer = box.Text end)
    box.FocusLost:Connect(function(enter)
        if enter then answer = box.Text end
    end)

    local parentOk = pcall(function() gui.Parent = svcCoreGui end)
    if not parentOk then
        local plr = svcPlayers.LocalPlayer
        if plr then pcall(function() gui.Parent = plr:WaitForChild("PlayerGui") end) end
    end

    local deadline = os.clock() + 120
    while answer == nil and os.clock() < deadline do
        task.wait(0.1)
    end
    pcall(function() gui:Destroy() end)
    return answer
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
    return true, nil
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

local function hardenGlobals()
    local saved = {}
    local names = { "loadstring", "dumpstring", "load" }
    for _, name in ipairs(names) do
        saved[name] = rawget(getfenv(), name)
        pcall(function() rawset(getfenv(), name, nil) end)
    end
    saved.__string_dump = string.dump
    pcall(function() string.dump = nil end)
    return saved
end

local function restoreGlobals(saved)
    for _, name in ipairs({ "loadstring", "dumpstring", "load" }) do
        pcall(function() rawset(getfenv(), name, saved[name]) end)
    end
    pcall(function() string.dump = saved.__string_dump end)
end

local function runBody(body)
    local startedAt = os.clock()
    setStatus("Запуск скрипта...")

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
        local compiledAt = os.clock()
        print(string.format("[Endoris] %d bytes, compiled in %.1fs", #body, compiledAt - startedAt))
        if not fn then
            warn("[Endoris] syntax error: " .. tostring(err))
            return
        end
        local blob = dumpFunction(fn)
        if blob then writeBytecodeCache(blob) end
    end

    local saved = hardenGlobals()
    local ok, runErr = pcall(fn)
    restoreGlobals(saved)

    print(string.format("[Endoris] body ran for %.1fs", os.clock() - startedAt))
    if not ok then
        warn("[Endoris] runtime error: " .. tostring(runErr))
        clearStatus()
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

local cached = readCache()
if cached and cached.until_ and os.time() < cached.until_ then
    local okCode = codeIsGood(cached.code)
    local body = okCode and loadBody(cached.code, uid) or nil
    if body then
        print("[Endoris] starting from cache")
        runBody(body)
        return
    end
end

for _ = 1, 5 do
    local code = showFrame("Endoris", "Введи код из канала")
    if not code or code == "" then
        return
    end
    local okCode, codeReason = codeIsGood(code)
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
        writeCache(code)
        runBody(body)
        return
    end
    warn("[Endoris] " .. tostring(reason))
end
