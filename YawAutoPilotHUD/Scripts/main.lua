local pawnPath = "/Game/ProjectWingman/Blueprints/PlayerActor/Player/FlyingPawn.FlyingPawn_C"
local gameplay, settings, textClass, panelClass, imageClass
local hudGreen = { R = 0.25, G = 1, B = 0.35, A = 1 }
local label, labelPanel, activePawn
local bindings = {}
local lastRefresh

local function updateBindings(now)
    if lastRefresh and now >= lastRefresh and now - lastRefresh < 0.5 then return end
    lastRefresh = now
    bindings = {}
    settings.AxisMappings:ForEach(function(_, element)
        local row = element:get()
        if row.AxisName:ToString() == "Yaw Axis" and row.Scale ~= 0 then
            -- Keep only value data. Unreal can replace its mapping array on rebind.
            bindings[#bindings + 1] = { key = row.Key.KeyName:ToString(), sign = row.Scale }
        end
    end)
end

local function bothHeld(pc)
    local left, right
    for _, binding in ipairs(bindings) do
        local value = pc:GetInputAnalogKeyState({ KeyName = FName(binding.key) })
        if math.abs(value) >= 0.5 then
            if value * binding.sign < 0 then left = binding.key else right = binding.key end
            if left and right and left ~= right then return true end
        end
    end
    return false
end

local previousPitch, previousRoll, previousDt
local pitchVelocity, rollVelocity = 0, 0

local function resetLevel()
    previousPitch, previousRoll, previousDt = nil, nil, nil
    pitchVelocity, rollVelocity = 0, 0
end

local function clampStick(value)
    return math.max(-1, math.min(1, value))
end

local function level(p, dt)
    local r = p:K2_GetActorRotation()
    local upright = math.cos(math.rad(r.Roll))
    if previousDt and previousDt > 0.0001 then
        -- Filter the observed change in attitude. Native body rates alone miss
        -- world-space pitch and bank changes during combined maneuvers.
        local weight = 1 - math.exp(-previousDt / 0.025)
        local measuredPitch = (r.Pitch - previousPitch) / previousDt
        local measuredRoll = ((r.Roll - previousRoll + 180) % 360 - 180) / previousDt
        pitchVelocity = pitchVelocity + weight * (measuredPitch - pitchVelocity)
        rollVelocity = rollVelocity + weight * (measuredRoll - rollVelocity)
    else
        pitchVelocity = p["p_Current pitch speed"] * upright
        rollVelocity = p["p_Current roll speed"]
    end
    previousPitch, previousRoll, previousDt = r.Pitch, r.Roll, dt
    -- Predicted angular error commands opposite stick before the level crossing.
    local pitch = upright * (r.Pitch + 0.42 * pitchVelocity) / math.max(8, 0.20 * p["l_Turn speed"])
    local roll = -(r.Roll + 0.28 * rollVelocity) / math.max(16, 0.15 * p.l_RollSpeed)
    p:Phys_PitchInput(clampStick(pitch))
    p:Phys_RollInput(clampStick(roll))
end

local function clearLabel()
    if label and label:IsValid() then label:RemoveFromParent() end
    label, labelPanel = nil, nil
end

local function edge(frame, x, y, width, height)
    local image = StaticConstructObject(imageClass, frame)
    image:SetColorAndOpacity(hudGreen)
    local slot = frame:AddChildToCanvas(image)
    slot:SetPosition({ X = x, Y = y })
    slot:SetSize({ X = width, Y = height })
end

local function showLabel(p)
    local hud = p.g_HUDWidget
    if not hud:IsValid() or not hud.PitchLadder:IsValid() then
        clearLabel()
        return
    end
    local panel = hud.PitchLadder
    if label and label:IsValid() and labelPanel == panel:GetAddress() then return end
    clearLabel()
    local frame = StaticConstructObject(panelClass, panel)
    frame:SetVisibility(3) -- HitTestInvisible, including its children
    local slot = panel:AddChildToCanvas(frame)
    label, labelPanel = frame, panel:GetAddress()
    local anchor = { X = 0.5, Y = 2 / 3 }
    slot:SetMinimum(anchor)
    slot:SetMaximum(anchor)
    slot:SetAlignment({ X = 0.5, Y = 0.5 })
    slot:SetZOrder(30)

    local text = StaticConstructObject(textClass, frame)
    text:SetText(FText("AUTO PILOT"))
    local color = text.ColorAndOpacity.SpecifiedColor
    color.R, color.G, color.B, color.A = hudGreen.R, hudGreen.G, hudGreen.B, 1
    local textSlot = frame:AddChildToCanvas(text)
    textSlot:SetAutoSize(true)
    text:ForceLayoutPrepass()
    local original = text:GetDesiredSize()
    local ratio = 22 / 24
    text:SetRenderScale({ X = ratio, Y = ratio })
    local width, height = original.X * ratio + 14, original.Y * ratio + 6
    textSlot:SetAlignment({ X = 0.5, Y = 0.5 })
    textSlot:SetPosition({ X = width / 2, Y = height / 2 })
    slot:SetSize({ X = width, Y = height })
    slot:SetPosition({ X = 0, Y = original.Y })
    local line = 2
    edge(frame, 0, 0, width, line)
    edge(frame, 0, height - line, width, line)
    edge(frame, 0, line, line, height - 2 * line)
    edge(frame, width - line, line, line, height - 2 * line)
end

local function stop()
    clearLabel()
    activePawn = nil
    resetLevel()
end

local function tick(ctx, delta)
    local p = ctx:get()
    local pc = gameplay:GetPlayerController(p, 0)
    if not pc:IsValid() or pc:K2_GetPawn():GetAddress() ~= p:GetAddress() then
        if activePawn == p:GetAddress() then stop() end
        return
    end
    if p.g_IsDestroyed or p.g_isPaused or gameplay:IsGamePaused(p) then
        if activePawn then stop() end
        return
    end
    updateBindings(gameplay:GetTimeSeconds(p))
    if not bothHeld(pc) then
        if activePawn then stop() end
        return
    end
    if activePawn and activePawn ~= p:GetAddress() then stop() end
    activePawn = p:GetAddress()
    level(p, delta:get())
    if p.NoHudMode or p.w_Hudless then clearLabel() else showLabel(p) end
end

local queued, ready = false, false
LoopAsync(200, function()
    if ready then return true end
    if queued then return end
    queued = true
    ExecuteInGameThread(function()
        gameplay = StaticFindObject("/Script/Engine.Default__GameplayStatics")
        settings = StaticFindObject("/Script/Engine.Default__InputSettings")
        textClass = StaticFindObject("/Script/UMG.TextBlock")
        panelClass = StaticFindObject("/Script/UMG.CanvasPanel")
        imageClass = StaticFindObject("/Script/UMG.Image")
        local tickPath, endPath = pawnPath .. ":ReceiveTick", pawnPath .. ":ReceiveEndPlay"
        if gameplay:IsValid() and settings:IsValid() and textClass:IsValid()
            and panelClass:IsValid() and imageClass:IsValid() and StaticFindObject(tickPath):IsValid() and StaticFindObject(endPath):IsValid() then
            RegisterHook(endPath, function(ctx)
                if activePawn == ctx:get():GetAddress() then stop() end
            end, function() end)
            RegisterHook(tickPath, tick, function() end)
            ready = true
            print("[YawAutoPilotHUD] ready\n")
        end
        queued = false
    end)
end)
