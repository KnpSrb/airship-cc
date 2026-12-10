-- ============================================================================
-- Hidden Sound Receiver for CC: Tweaked (Minecraft NeoForge 1.21.1)
-- Synthesizes a deep, slow, loud 48kHz WW2-style Air-Raid Siren!
-- Install on the hidden computer as: startup.lua
-- ============================================================================

local PROTOCOL = "prank123"

local spk = assert(peripheral.find("speaker"), "Speaker not found! Attach a Speaker to any side.")
local modem = assert(peripheral.find("modem"), "Modem not found! Attach an Ender/Wireless Modem.")

local function buildAirRaidChunks()
    local rate = 48000
    local chunkSamples = 72000 -- 1.5s per chunk
    local numChunks = 4        -- 6.0s per full slow air-raid siren wave
    local total = chunkSamples * numChunks
    local chunks = {}
    local phase = 0
    local twoPi = 2 * math.pi
    local fadeLen = 300

    local idx = 0
    for c = 1, numChunks do
        local buf = {}
        for j = 1, chunkSamples do
            idx = idx + 1
            local u = (idx - 1) / (total - 1)
            local norm
            if u < 0.48 then
                local p = u / 0.48
                norm = 0.5 - 0.5 * math.cos(math.pi * p)
            else
                local p = (u - 0.48) / 0.52
                norm = 0.5 + 0.5 * math.cos(math.pi * p)
            end
            local freq = 180 + 500 * norm -- 180 Hz -> 680 Hz -> 180 Hz

            phase = phase + twoPi * freq / rate
            if phase >= twoPi then
                phase = phase - twoPi
            end

            local raw = math.sin(phase)
                + 0.55 * math.sin(2 * phase)
                + 0.35 * math.sin(3 * phase)
                + 0.15 * math.sin(4 * phase)

            local env = 1.0
            if idx <= fadeLen then
                env = idx / fadeLen
            elseif idx > total - fadeLen then
                env = (total - idx + 1) / fadeLen
            end

            local val = math.floor(raw * 82 * env + 0.5)
            if val > 127 then val = 127 end
            if val < -127 then val = -127 end
            buf[j] = val

            if idx % 20000 == 0 then
                os.queueEvent("siren_yield")
                os.pullEvent("siren_yield")
            end
        end
        chunks[c] = buf
    end
    return chunks
end

term.clear()
term.setCursorPos(1, 1)
print("Generating Air-Raid siren...")
local SIREN_CHUNKS = buildAirRaidChunks()

rednet.open(peripheral.getName(modem))

local function playCustomSiren(cycles)
    pcall(spk.stop)
    sleep(0.1)
    for _ = 1, (cycles or 2) do
        for _, buf in ipairs(SIREN_CHUNKS) do
            while not spk.playAudio(buf, 3.0) do
                local ev, _, p2, p3 = os.pullEvent()
                if ev == "rednet_message" and p3 == PROTOCOL and p2 == "stop" then
                    pcall(spk.stop)
                    return
                end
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
            playCustomSiren(msg.cycles or 2)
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
