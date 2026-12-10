-- ============================================================================
-- Wireless Prank Remote for CC: Tweaked (Pocket Computer or Computer)
-- Supports keyboard keys AND mouse clicks on screen.
-- ============================================================================

local PROTOCOL = "prank123"

local modem = assert(peripheral.find("modem"), "Modem not found! Use Wireless/Ender Modem.")
rednet.open(peripheral.getName(modem))

local SOUNDS = {
    { key = "1", name = "Creeper",  sound = "entity.creeper.primed" },
    { key = "2", name = "Enderman", sound = "entity.enderman.scream" },
    { key = "3", name = "HE Shell", seq = {
        { sound = "createbigcannons:shell_flying",    vol = 2.0, pitch = 1.0, delay = 1.2 },
        { sound = "createbigcannons:shell_explosion", vol = 2.5, pitch = 1.0, delay = 0 },
    } },
    { key = "4", name = "Warden",   sound = "entity.warden.roar" },
    { key = "5", name = "Chest",    sound = "block.chest.open" },
    { key = "6", name = "Break",    sound = "entity.item.break" },
    { key = "7", name = "Ghast",    sound = "entity.ghast.scream" },
    { key = "8", name = "Cave",     sound = "ambient.cave" },
    { key = "9", name = "Goat",     sound = "entity.goat.screaming.ambient" },
}

-- Manual-only Alarm Siren (never triggered by Auto mode)
local ALARM = {
    name = "ALARM!",
    seq = {
        { sound = "block.note_block.bit", vol = 3.0, pitch = 1.8, delay = 0.3 },
        { sound = "block.note_block.bit", vol = 3.0, pitch = 1.0, delay = 0.3 },
        { sound = "block.note_block.bit", vol = 3.0, pitch = 1.8, delay = 0.3 },
        { sound = "block.note_block.bit", vol = 3.0, pitch = 1.0, delay = 0.3 },
        { sound = "block.note_block.bit", vol = 3.0, pitch = 1.8, delay = 0.3 },
        { sound = "block.note_block.bit", vol = 3.0, pitch = 1.0, delay = 0.3 },
        { sound = "block.note_block.bit", vol = 3.0, pitch = 1.8, delay = 0.3 },
        { sound = "block.note_block.bit", vol = 3.0, pitch = 1.0, delay = 0 },
    }
}

local isColor = term.isColor()
local autoMode = false
local autoCountdown = 0
local statusMsg = "Ready"
local timerId = nil

local function setColors(fg, bg)
    if isColor then
        term.setTextColor(fg)
        term.setBackgroundColor(bg)
    else
        local useWhiteBg = (bg == colors.white or bg == colors.lime or bg == colors.orange)
        term.setTextColor(useWhiteBg and colors.black or colors.white)
        term.setBackgroundColor(useWhiteBg and colors.white or colors.black)
    end
end

local function sendSound(item)
    if item.seq then
        rednet.broadcast({ seq = item.seq }, PROTOCOL)
    else
        rednet.broadcast({ sound = item.sound, vol = 1.8, pitch = 1.0 }, PROTOCOL)
    end
    statusMsg = "Sent: " .. item.name
end

local function stopSounds()
    rednet.broadcast("stop", PROTOCOL)
    statusMsg = "Stopped all"
end

local function scheduleAuto()
    autoCountdown = math.random(15, 45)
end

local function draw()
    setColors(colors.white, colors.black)
    term.clear()

    term.setCursorPos(1, 1)
    setColors(colors.yellow, colors.black)
    term.write("=== PRANK REMOTE ===")

    for i, item in ipairs(SOUNDS) do
        term.setCursorPos(1, i + 1)
        setColors(colors.cyan, colors.black)
        term.write("[" .. item.key .. "] ")
        setColors(colors.white, colors.black)
        term.write(item.name)
    end

    term.setCursorPos(1, 11)
    setColors(colors.black, colors.orange)
    term.write("[F] ALARM (manual) ")

    term.setCursorPos(1, 12)
    if autoMode then
        setColors(colors.black, colors.lime)
        term.write("[A] Auto: ON (" .. autoCountdown .. "s) ")
    else
        setColors(colors.white, colors.gray)
        term.write("[A] Auto: OFF      ")
    end

    term.setCursorPos(1, 13)
    setColors(colors.white, colors.red)
    term.write("[0] Stop Sound     ")

    term.setCursorPos(1, 14)
    setColors(colors.lightGray, colors.black)
    term.write("[X] Exit")

    term.setCursorPos(1, 16)
    setColors(colors.lime, colors.black)
    term.write("> " .. statusMsg)
end

math.randomseed(os.epoch("utc"))
timerId = os.startTimer(1)
draw()

while true do
    local ev, p1, p2, p3 = os.pullEvent()

    if ev == "char" then
        if p1 == "0" then
            stopSounds()
            draw()
        else
            local idx = tonumber(p1)
            if idx and SOUNDS[idx] then
                sendSound(SOUNDS[idx])
                draw()
            end
        end

    elseif ev == "key" then
        if p1 == keys.f then
            sendSound(ALARM)
            draw()
        elseif p1 == keys.a then
            autoMode = not autoMode
            if autoMode then
                scheduleAuto()
                statusMsg = "Auto ON"
            else
                statusMsg = "Auto OFF"
            end
            draw()
        elseif p1 == keys.x then
            setColors(colors.white, colors.black)
            term.clear()
            term.setCursorPos(1, 1)
            break
        end

    elseif ev == "mouse_click" and p1 == 1 then
        local y = p3
        if y >= 2 and y <= 10 then
            sendSound(SOUNDS[y - 1])
            draw()
        elseif y == 11 then
            sendSound(ALARM)
            draw()
        elseif y == 12 then
            autoMode = not autoMode
            if autoMode then
                scheduleAuto()
                statusMsg = "Auto ON"
            else
                statusMsg = "Auto OFF"
            end
            draw()
        elseif y == 13 then
            stopSounds()
            draw()
        elseif y == 14 then
            setColors(colors.white, colors.black)
            term.clear()
            term.setCursorPos(1, 1)
            break
        end

    elseif ev == "timer" and p1 == timerId then
        timerId = os.startTimer(1)
        if autoMode then
            autoCountdown = autoCountdown - 1
            if autoCountdown <= 0 then
                local pick = SOUNDS[math.random(1, #SOUNDS)]
                sendSound(pick)
                scheduleAuto()
            end
            draw()
        end
    end
end
