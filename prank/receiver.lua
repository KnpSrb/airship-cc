-- ============================================================================
-- Hidden Sound Receiver for CC: Tweaked (Minecraft NeoForge 1.21.1)
-- Includes built-in synthesized 48kHz loud Air-Raid / Bunker Siren!
-- Install on the hidden computer as: startup.lua
-- ============================================================================

local PROTOCOL = "prank123"

local spk = assert(peripheral.find("speaker"), "Speaker not found! Attach a Speaker to any side.")
local modem = assert(peripheral.find("modem"), "Modem not found! Attach an Ender/Wireless Modem.")

local function buildSirenBuffer()
    local rate = 48000
    local samples = 60000 -- 1.25s per wail cycle
    local buf = {}
    local phase = 0
    local twoPi = 2 * math.pi
    local fadeLen = 150

    for i = 1, samples do
        local u = (i - 1) / (samples - 1)
        local freq
        if u < 0.5 then
            freq = 380 + 570 * (u * 2)
        else
            freq = 950 - 570 * ((u - 0.5) * 2)
        end

        phase = phase + twoPi * freq / rate
        if phase >= twoPi then
            phase = phase - twoPi
        end

        local raw = math.sin(phase)
            + 0.45 * math.sin(3 * phase)
            + 0.25 * math.sin(5 * phase)
        local env = 1.0
        if i <= fadeLen then
            env = i / fadeLen
        elseif i > samples - fadeLen then
            env = (samples - i + 1) / fadeLen
        end

        local val = math.floor(raw * 95 * env + 0.5)
        if val > 127 then val = 127 end
        if val < -127 then val = -127 end
        buf[i] = val

        if i % 20000 == 0 then
            os.queueEvent("siren_yield")
            os.pullEvent("siren_yield")
        end
    end
    return buf
end

term.clear()
term.setCursorPos(1, 1)
print("Generating siren audio...")
local SIREN_BUF = buildSirenBuffer()

rednet.open(peripheral.getName(modem))

local function playCustomSiren(cycles)
    pcall(spk.stop)
    sleep(0.1)
    for _ = 1, (cycles or 4) do
        while not spk.playAudio(SIREN_BUF, 3.0) do
            local ev, _, p2, p3 = os.pullEvent()
            if ev == "rednet_message" and p3 == PROTOCOL and p2 == "stop" then
                pcall(spk.stop)
                return
            end
        end
    end
end

term.clear()
term.setCursorPos(1, 1)
print("Prank receiver ready!")
print("Protocol: " .. PROTOCOL)
print("ID: " .. os.getComputerID())

while true do
    local _, msg = rednet.receive(PROTOCOL)
    if type(msg) == "table" then
        if msg.custom == "siren" then
            playCustomSiren(msg.cycles or 4)
        elseif type(msg.seq) == "table" then
            for _, step in ipairs(msg.seq) do
                if step.sound then
                    pcall(spk.playSound, step.sound, step.vol or 2.0, step.pitch or 1.0)
                end
                if step.delay and step.delay > 0 then
                    sleep(step.delay)
                end
            end
        elseif msg.sound then
            pcall(spk.playSound, msg.sound, msg.vol or 1.8, msg.pitch or 1.0)
        end
    elseif msg == "stop" then
        pcall(spk.stop)
    end
end
