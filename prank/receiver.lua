-- ============================================================================
-- Hidden Sound Receiver for CC: Tweaked (Minecraft NeoForge 1.21.1)
-- Install on the hidden computer as: startup.lua
-- ============================================================================

local PROTOCOL = "prank123"

local spk = assert(peripheral.find("speaker"), "Speaker not found! Attach a Speaker to any side.")
local modem = assert(peripheral.find("modem"), "Modem not found! Attach an Ender/Wireless Modem.")
rednet.open(peripheral.getName(modem))

term.clear()
term.setCursorPos(1, 1)
print("Prank receiver ready!")
print("Protocol: " .. PROTOCOL)
print("ID: " .. os.getComputerID())

while true do
    local _, msg = rednet.receive(PROTOCOL)
    if type(msg) == "table" then
        if type(msg.seq) == "table" then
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
