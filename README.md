# Airship OS — CC: Tweaked + Create: Aeronautics (NeoForge 1.21.1)

Бортовая панель управления дирижаблем на чистом **CC: Tweaked** без сторонних аддонов (через цифровой и аналоговый редстоун `0..15`).

## Установка в компьютер в игре

```text
rm startup.lua
wget https://raw.githubusercontent.com/KnpSrb/airship-cc/main/startup.lua startup.lua
reboot
```

## Подключение (под кабину со скриншота: Монитор сверху, Speaker справа, Redstone Relay слева)

* **На компьютере:**
  * `back` (сзади) → Тяга `0..15` (`Analog Clutch` / `Analog Transmission` / `Portable Engine`)
  * `bottom` (снизу) → Датчик высоты `0..15` (`Altitude Sensor`)
* **На `Redstone Relay` (слева от компьютера):**
  * `top` (сверху) → Горелка `0..15` (`Hot Air Burner`)
  * `bottom` (снизу) → Двигатель ON/OFF (`Clutch`)
  * `back` / `left` / `right` / `front` → Реверс, рули, тревога (опционально)
