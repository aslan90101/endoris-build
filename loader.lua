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

local function fetchViaHosts()
    for _, host in ipairs(ENDORIS_BODY_HOSTS) do
        local ok, res = pcall(function() return game:HttpGet(host) end)
        if ok and type(res) == "string" and res ~= "" and not looksLikeJsonRefusal(res) then
            return res, nil
        end
    end
    return nil, "Не удалось скачать скрипт.\nВключи VPN и попробуй снова."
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

local function fetchBody(code, uid)
    if #ENDORIS_WORKER_HOSTS > 0 then
        local body, reason = fetchViaWorker(code, uid)
        if body then return body, nil end
        if reason then return nil, reason end
    end
    return fetchViaHosts()
end

local plr = localPlayer()
local uid = tostring(plr and plr.UserId or 0)

local cached = readCache()
if cached and cached.until_ and os.time() < cached.until_ then
    local okCode = codeIsGood(cached.code)
    local body = okCode and fetchBody(cached.code, uid) or nil
    if body then
        local fn, err = loadstring(body)
        if fn then
            pcall(fn)
            return
        end
        warn("[Endoris] " .. tostring(err))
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
        body, reason = fetchBody(code, uid)
    else
        reason = codeReason
    end
    if body then
        writeCache(code)
        local fn, err = loadstring(body)
        if fn then
            pcall(fn)
        else
            warn("[Endoris] " .. tostring(err))
        end
        return
    end
    warn("[Endoris] " .. tostring(reason))
end
