# Airship OS — CC: Tweaked + Create: Aeronautics (NeoForge 1.21.1)

Бортовая панель управления дирижаблем на чистом **CC: Tweaked** без сторонних аддонов (через цифровой и аналоговый редстоун `0..15`).

## Установка в компьютер в игре

```text
wget https://raw.githubusercontent.com/KnpSrb/airship-cc/main/startup.lua startup.lua
reboot
```

*(Если файл `startup.lua` уже существует, сначала удалите его командой `rm startup.lua`.)*

## Подключение сторон (по умолчанию)

* **Монитор (`Advanced Monitor` от 2×2):** сверху (`top`) или через `Wired Modem`.
* **На компьютере:**
  * `back` → Тяга `0..15` (`Analog Clutch` / `Analog Transmission` / `Portable Engine`)
  * `left` → Горелка `0..15` (`Hot Air Burner`)
  * `right` → Двигатель ON/OFF (главное `Clutch`, при необходимости смените `invertEngineClutch`)
  * `bottom` → Вход высоты `0..15` (`Altitude Sensor`)
* **Дополнительно (`Redstone Relay` по кабелю с `Wired Modem`):**
  * `back` → Реверс (`Gearshift`)
  * `left` / `right` → Поворот влево / вправо
  * `top` → Шасси / трап
  * `bottom` → Огни
  * `front` → Вход тревоги (`Optical Sensor` / компаратор)
