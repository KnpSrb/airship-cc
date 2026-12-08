-- ============================================================================
-- Airship OS (Pure CC: Tweaked + Create: Aeronautics, NeoForge 1.21.1)
-- No Create: Avionics required! Uses digital & analog redstone (0..15).
-- ============================================================================

local CONFIG = {
    -- Base burner level (0..15) used to hover when AUTO ALT matches target
    hoverBurner = 7,
    -- How strongly AUTO ALT reacts to height error (1..4 recommended)
    autoGain = 2,
    -- In Create, a Clutch TRANSMITS power when redstone is OFF (false),
    -- and STOPS when redstone is ON (true). Set false if using an Engine switch.
    invertEngineClutch = true,
    -- Auto-beep interval (seconds) while alarm_in is active
    alarmBeepInterval = 1.0,

    -- Pin mapping:
    -- dev = "computer" -> sides of this computer itself
    -- dev = "relay"    -> first auto-detected Redstone Relay (side or wired modem)
    -- dev = "redstone_relay_0" -> specific Redstone Relay by wired network name
    -- side = "top" | "bottom" | "left" | "right" | "front" | "back"
    -- Set entry to nil if unused.
    io = {
        -- Primary channels (work on bare computer if monitor is on "top" or cable)
        throttle    = { dev = "computer", side = "back"   }, -- Analog 0..15 (Analog Clutch/Engine)
        burner      = { dev = "computer", side = "left"   }, -- Analog 0..15 (Hot Air Burner)
        engine      = { dev = "computer", side = "right"  }, -- Digital ON/OFF (Clutch / Engine)
        alt_sensor  = { dev = "computer", side = "bottom" }, -- Analog IN 0..15 (Altitude Sensor)

        -- Extra channels (auto-use a Redstone Relay if attached; ignored safely if absent)
        reverse     = { dev = "relay", side = "back"   }, -- Digital ON/OFF (Gearshift)
        steer_left  = { dev = "relay", side = "left"   }, -- Digital ON/OFF (Port thruster/rudder)
        steer_right = { dev = "relay", side = "right"  }, -- Digital ON/OFF (Starboard thruster/rudder)
        gear        = { dev = "relay", side = "top"    }, -- Digital ON/OFF (Landing gear / ramp)
        lights      = { dev = "relay", side = "bottom" }, -- Digital ON/OFF (Lights / beacon)
        alarm_in    = { dev = "relay", side = "front"  }, -- Digital/Analog IN (Optical/Stress sensor)
    }
}

-- ============================================================================
-- Internal State
-- ============================================================================
local state = {
    throttle = 0,     -- 0..15
    burner = 0,       -- 0..15
    autoAlt = false,  -- boolean
    targetAlt = 8,    -- 0..15
    steer = 0,        -- -1 = left, 0 = center, 1 = right
    engine = false,   -- boolean (desired ON/OFF)
    reverse = false,  -- boolean
    gear = true,      -- boolean (true = UP/stowed, false = DOWN/deployed)
    lights = false,   -- boolean

    altIn = 0,        -- 0..15 read from alt_sensor
    alarmIn = 0,      -- 0..15 read from alarm_in
    muted = false,
    lastBeepTime = 0,
}

local mon = nil
local monName = nil
local speaker = nil
local relay = nil
local buttons = {}
local monW, monH = 0, 0

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function round(v)
    return math.floor(v + 0.5)
end

-- ============================================================================
-- Peripherals & IO Helpers
-- ============================================================================
local function refreshPeripherals()
    mon = peripheral.find("monitor")
    monName = mon and peripheral.getName(mon) or nil
    speaker = peripheral.find("speaker")
    relay = peripheral.find("redstone_relay")
end

local function resolveDevice(devSpec)
    if not devSpec then return nil end
    if devSpec == "computer" then
        return redstone
    elseif devSpec == "relay" then
        return relay
    elseif peripheral.isPresent(devSpec) then
        return peripheral.wrap(devSpec)
    end
    return nil
end

local function setAnalog(channelName, level)
    local cfg = CONFIG.io[channelName]
    if not cfg then return end
    local dev = resolveDevice(cfg.dev)
    if not dev or not dev.setAnalogOutput then return end
    dev.setAnalogOutput(cfg.side, clamp(round(level), 0, 15))
end

local function setDigital(channelName, on)
    local cfg = CONFIG.io[channelName]
    if not cfg then return end
    local dev = resolveDevice(cfg.dev)
    if not dev or not dev.setOutput then return end
    dev.setOutput(cfg.side, not not on)
end

local function getAnalog(channelName)
    local cfg = CONFIG.io[channelName]
    if not cfg then return 0 end
    local dev = resolveDevice(cfg.dev)
    if not dev or not dev.getAnalogInput then return 0 end
    return dev.getAnalogInput(cfg.side) or 0
end

local function beepClick(pitch)
    if speaker and not state.muted then
        pcall(speaker.playNote, "hat", 0.5, pitch or 14)
    end
end

local function beepAlarm()
    if speaker and not state.muted then
        pcall(speaker.playNote, "bit", 1.0, 18)
    end
end

local function applyOutputs()
    setAnalog("throttle", state.throttle)
    setAnalog("burner", state.burner)

    local engSignal = state.engine
    if CONFIG.invertEngineClutch then
        engSignal = not engSignal
    end
    setDigital("engine", engSignal)

    setDigital("reverse", state.reverse)
    setDigital("steer_left", state.steer == -1)
    setDigital("steer_right", state.steer == 1)
    -- gear=true (UP) -> signal false; gear=false (DOWN) -> signal true
    setDigital("gear", not state.gear)
    setDigital("lights", state.lights)
end

local function updateSensorsAndAuto()
    local newAlt = clamp(getAnalog("alt_sensor"), 0, 15)
    local newAlarm = clamp(getAnalog("alarm_in"), 0, 15)
    local changed = (newAlt ~= state.altIn) or ((newAlarm > 0) ~= (state.alarmIn > 0)) or (newAlarm ~= state.alarmIn)
    state.altIn = newAlt
    state.alarmIn = newAlarm

    if state.autoAlt then
        local err = state.targetAlt - state.altIn
        local desired = clamp(round(CONFIG.hoverBurner + err * CONFIG.autoGain), 0, 15)
        if desired ~= state.burner then
            state.burner = desired
            setAnalog("burner", state.burner)
            changed = true
        end
    end

    if state.alarmIn > 0 then
        local now = os.clock()
        if now - state.lastBeepTime >= CONFIG.alarmBeepInterval then
            state.lastBeepTime = now
            beepAlarm()
        end
    end

    return changed
end

-- ============================================================================
-- Monitor Drawing & Touch UI
-- ============================================================================
local function addButton(x1, y1, x2, y2, onClick)
    table.insert(buttons, { x1 = x1, y1 = y1, x2 = x2, y2 = y2, onClick = onClick })
end

local function drawBoxText(x, y, text, fg, bg)
    mon.setCursorPos(x, y)
    mon.setTextColor(fg)
    mon.setBackgroundColor(bg)
    mon.write(text)
    return x + #text - 1
end

local function drawSliderRow(y, label, value, maxVal, fillCol, onSet)
    local segW = (monW >= 48) and 2 or 1
    local minusX1 = 2
    local minusX2 = drawBoxText(minusX1, y, "[-]", colors.white, colors.gray)
    addButton(minusX1, y, minusX2, y, function()
        onSet(clamp(value - 1, 0, maxVal))
    end)

    local barX = minusX2 + 2
    for i = 1, maxVal do
        local sx = barX + (i - 1) * segW
        local filled = (i <= value)
        local bg = filled and fillCol or colors.lightGray
        local ch = string.rep(" ", segW)
        drawBoxText(sx, y, ch, colors.white, bg)
        local valCapture = i
        addButton(sx, y, sx + segW - 1, y, function()
            onSet(valCapture)
        end)
    end

    local plusX1 = barX + maxVal * segW + 1
    local plusX2 = drawBoxText(plusX1, y, "[+]", colors.white, colors.gray)
    addButton(plusX1, y, plusX2, y, function()
        onSet(clamp(value + 1, 0, maxVal))
    end)

    local stopX1 = plusX2 + 2
    local stopX2 = drawBoxText(stopX1, y, "[0]", colors.white, colors.red)
    addButton(stopX1, y, stopX2, y, function()
        onSet(0)
    end)
end

local function configureMonitorScale()
    if not mon then return end
    mon.setTextScale(1)
    monW, monH = mon.getSize()
    if monW < 34 or monH < 17 then
        mon.setTextScale(0.5)
        monW, monH = mon.getSize()
    end
end

local function drawTerminalSummary()
    term.setBackgroundColor(colors.black)
    term.setTextColor(colors.cyan)
    term.clear()
    term.setCursorPos(1, 1)
    print("== AIRSHIP OS (Redstone Mode) ==")
    term.setTextColor(colors.white)
    print("Monitor : " .. (mon and (monName .. " (" .. monW .. "x" .. monH .. ")") or "NOT FOUND"))
    print("Relay   : " .. (relay and peripheral.getName(relay) or "Not attached (4 ch mode)"))
    print("Speaker : " .. (speaker and peripheral.getName(speaker) or "Not attached"))
    print("")
    print(string.format("Throttle: %2d/15 | Burner: %2d/15%s", state.throttle, state.burner, state.autoAlt and " [AUTO]" or ""))
    print(string.format("Engine  : %-3s   | Rev   : %-3s", state.engine and "ON" or "OFF", state.reverse and "ON" or "OFF"))
    print(string.format("Steer   : %-5s | Gear  : %s", state.steer == -1 and "LEFT" or (state.steer == 1 and "RIGHT" or "CTR"), state.gear and "UP" or "DOWN"))
    print(string.format("Alt In  : %2d/15 | Alarm : %s", state.altIn, state.alarmIn > 0 and ("ON(" .. state.alarmIn .. ")") or "OK"))
    print("")
    term.setTextColor(colors.yellow)
    print("Keys: W/S Thrust | Q/E Burner | A/D Steer")
    print("R Rev | G Gear | L Lights | H AutoAlt | Space Stop")
    print("X Safe Exit")
end

local function drawMonitor()
    if not mon then return end
    buttons = {}

    if not mon.isColor() then
        mon.clear()
        mon.setCursorPos(1, 1)
        mon.write("Need Advanced Monitor")
        mon.setCursorPos(1, 2)
        mon.write("for touch & colors.")
        return
    end

    if monW < 34 or monH < 17 then
        mon.setBackgroundColor(colors.black)
        mon.setTextColor(colors.red)
        mon.clear()
        mon.setCursorPos(1, 1)
        mon.write("Monitor too small!")
        mon.setCursorPos(1, 2)
        mon.write("Use >= 2x2 Adv Mon")
        return
    end

    mon.setBackgroundColor(colors.black)
    mon.clear()

    -- Row 1: Header
    local headerBg = (state.alarmIn > 0) and colors.red or colors.blue
    drawBoxText(1, 1, string.rep(" ", monW), colors.white, headerBg)
    drawBoxText(2, 1, "AIRSHIP OS", colors.white, headerBg)
    local badge = (state.alarmIn > 0) and "!! ALARM !!" or (state.engine and "ENG: ACTIVE" or "ENG: IDLE")
    drawBoxText(monW - #badge, 1, badge, colors.white, headerBg)

    -- Row 2-3: Throttle
    drawBoxText(2, 2, "THROTTLE", colors.lightBlue, colors.black)
    local thrTxt = string.format("%2d/15", state.throttle)
    drawBoxText(monW - #thrTxt, 2, thrTxt, colors.white, colors.black)
    drawSliderRow(3, "THROTTLE", state.throttle, 15, colors.lime, function(v)
        state.throttle = v
        beepClick(14)
    end)

    -- Row 4-5: Burner
    drawBoxText(2, 4, "BURNER", colors.orange, colors.black)
    local brnTxt = string.format("%2d/15%s", state.burner, state.autoAlt and " [AUTO]" or "")
    drawBoxText(monW - #brnTxt, 4, brnTxt, state.autoAlt and colors.yellow or colors.white, colors.black)
    drawSliderRow(5, "BURNER", state.burner, 15, colors.orange, function(v)
        state.autoAlt = false
        state.burner = v
        beepClick(12)
    end)

    -- Row 6: Auto Altitude Hold
    drawBoxText(2, 6, "AUTO:", colors.lightGray, colors.black)
    local autoLbl = state.autoAlt and "[ON ]" or "[OFF]"
    local autoBg = state.autoAlt and colors.green or colors.gray
    local ax2 = drawBoxText(8, 6, autoLbl, colors.white, autoBg)
    addButton(8, 6, ax2, 6, function()
        state.autoAlt = not state.autoAlt
        beepClick(16)
    end)

    drawBoxText(14, 6, "TGT:", colors.lightGray, colors.black)
    local tx1 = drawBoxText(18, 6, "[-]", colors.white, colors.gray)
    addButton(18, 6, tx1, 6, function()
        state.targetAlt = clamp(state.targetAlt - 1, 0, 15)
        beepClick(11)
    end)
    drawBoxText(22, 6, string.format("%2d", state.targetAlt), colors.yellow, colors.black)
    local tx2 = drawBoxText(25, 6, "[+]", colors.white, colors.gray)
    addButton(25, 6, tx2, 6, function()
        state.targetAlt = clamp(state.targetAlt + 1, 0, 15)
        beepClick(13)
    end)
    drawBoxText(29, 6, string.format("IN:%02d", state.altIn), colors.cyan, colors.black)

    -- Row 8: Steering
    drawBoxText(2, 8, "STEER:", colors.lightGray, colors.black)
    local lx2 = drawBoxText(9, 8, "[< LEFT]", colors.white, state.steer == -1 and colors.cyan or colors.gray)
    addButton(9, 8, lx2, 8, function()
        state.steer = (state.steer == -1) and 0 or -1
        beepClick(12)
    end)
    local cx2 = drawBoxText(18, 8, "[ CTR ]", colors.white, state.steer == 0 and colors.blue or colors.gray)
    addButton(18, 8, cx2, 8, function()
        state.steer = 0
        beepClick(10)
    end)
    local rx2 = drawBoxText(26, 8, "[RIGHT >]", colors.white, state.steer == 1 and colors.cyan or colors.gray)
    addButton(26, 8, rx2, 8, function()
        state.steer = (state.steer == 1) and 0 or 1
        beepClick(12)
    end)

    -- Row 10-11: System Toggles (2x2 clean grid)
    local engLbl = state.engine and "[ ENG: ON  ]" or "[ ENG: OFF ]"
    local ex2 = drawBoxText(2, 10, engLbl, colors.white, state.engine and colors.green or colors.red)
    addButton(2, 10, ex2, 10, function()
        state.engine = not state.engine
        beepClick(15)
    end)

    local revLbl = state.reverse and "[ REV: ON  ]" or "[ REV: OFF ]"
    local rvx2 = drawBoxText(16, 10, revLbl, colors.white, state.reverse and colors.orange or colors.gray)
    addButton(16, 10, rvx2, 10, function()
        state.reverse = not state.reverse
        beepClick(13)
    end)

    local gearLbl = state.gear and "[ GEAR: UP ]" or "[ GEAR: DN ]"
    local gx2 = drawBoxText(2, 11, gearLbl, colors.white, state.gear and colors.blue or colors.brown)
    addButton(2, 11, gx2, 11, function()
        state.gear = not state.gear
        beepClick(11)
    end)

    local lgtLbl = state.lights and "[ LGHT:ON  ]" or "[ LGHT:OFF ]"
    local lgx2 = drawBoxText(
        16,
        11,
        lgtLbl,
        state.lights and colors.black or colors.white,
        state.lights and colors.yellow or colors.gray
    )
    addButton(16, 11, lgx2, 11, function()
        state.lights = not state.lights
        beepClick(14)
    end)

    -- Row 13: Altitude Sensor Readout Bar
    drawBoxText(2, 13, "ALT IN:", colors.cyan, colors.black)
    local bar = string.rep("|", state.altIn) .. string.rep(".", 15 - state.altIn)
    drawBoxText(10, 13, bar, colors.cyan, colors.black)
    drawBoxText(26, 13, string.format("%2d/15", state.altIn), colors.white, colors.black)

    -- Row 14: Alarm & Mute
    drawBoxText(2, 14, "ALARM :", colors.lightGray, colors.black)
    if state.alarmIn > 0 then
        drawBoxText(10, 14, string.format("WARN(%2d)", state.alarmIn), colors.white, colors.red)
    else
        drawBoxText(10, 14, "OK      ", colors.lime, colors.black)
    end
    local muteLbl = state.muted and "[UNMUTE]" or "[ MUTE ]"
    local mx2 = drawBoxText(20, 14, muteLbl, colors.white, state.muted and colors.orange or colors.gray)
    addButton(20, 14, mx2, 14, function()
        state.muted = not state.muted
    end)

    -- Row 16-17: Diagnostics & Footer
    local rStatus = relay and "Relay:OK" or "Relay:--"
    local sStatus = speaker and "Spk:OK" or "Spk:--"
    drawBoxText(2, 16, rStatus .. " | " .. sStatus, colors.lightGray, colors.black)
    local stopX2 = drawBoxText(22, 16, "[ALL STOP]", colors.white, colors.red)
    addButton(22, 16, stopX2, 16, function()
        state.throttle = 0
        state.autoAlt = false
        state.burner = 0
        state.engine = false
        state.steer = 0
        beepClick(8)
    end)

    drawBoxText(2, 17, "W/S:Thr Q/E:Brn A/D:Str H:Auto", colors.gray, colors.black)
end

local function renderAll()
    updateSensorsAndAuto()
    applyOutputs()
    drawMonitor()
    drawTerminalSummary()
end

-- ============================================================================
-- Main Loop
-- ============================================================================
refreshPeripherals()
configureMonitorScale()
updateSensorsAndAuto()
renderAll()

local tickTimer = os.startTimer(0.2)

while true do
    local ev, p1, p2, p3 = os.pullEvent()

    if ev == "monitor_touch" and monName and p1 == monName then
        local hit = false
        for _, b in ipairs(buttons) do
            if p2 >= b.x1 and p2 <= b.x2 and p3 >= b.y1 and p3 <= b.y2 then
                b.onClick(p2, p3)
                hit = true
                break
            end
        end
        if hit then
            renderAll()
        end

    elseif ev == "key" then
        local changed = true
        if p1 == keys.w then
            state.throttle = clamp(state.throttle + 1, 0, 15)
        elseif p1 == keys.s then
            state.throttle = clamp(state.throttle - 1, 0, 15)
        elseif p1 == keys.q then
            state.autoAlt = false
            state.burner = clamp(state.burner - 1, 0, 15)
        elseif p1 == keys.e then
            state.autoAlt = false
            state.burner = clamp(state.burner + 1, 0, 15)
        elseif p1 == keys.a then
            state.steer = clamp(state.steer - 1, -1, 1)
        elseif p1 == keys.d then
            state.steer = clamp(state.steer + 1, -1, 1)
        elseif p1 == keys.r then
            state.reverse = not state.reverse
        elseif p1 == keys.g then
            state.gear = not state.gear
        elseif p1 == keys.l then
            state.lights = not state.lights
        elseif p1 == keys.h then
            state.autoAlt = not state.autoAlt
        elseif p1 == keys.m then
            state.muted = not state.muted
        elseif p1 == keys.space then
            state.throttle = 0
            state.autoAlt = false
            state.burner = 0
            state.engine = false
            state.steer = 0
        elseif p1 == keys.x then
            state.throttle = 0
            state.burner = 0
            state.engine = false
            state.steer = 0
            applyOutputs()
            term.setBackgroundColor(colors.black)
            term.setTextColor(colors.white)
            term.clear()
            term.setCursorPos(1, 1)
            print("Airship OS stopped safely.")
            break
        else
            changed = false
        end
        if changed then
            beepClick(13)
            renderAll()
        end

    elseif ev == "redstone" then
        if updateSensorsAndAuto() then
            renderAll()
        end

    elseif ev == "timer" and p1 == tickTimer then
        tickTimer = os.startTimer(0.2)
        if updateSensorsAndAuto() then
            renderAll()
        end

    elseif ev == "peripheral" or ev == "peripheral_detach" or ev == "monitor_resize" then
        refreshPeripherals()
        configureMonitorScale()
        renderAll()
    end
end
