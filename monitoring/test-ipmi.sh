#!/bin/sh
# The parser reads only these fixtures. No controller or device is involved.
set -eu
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
parse() {
  jq -Rrse --arg prefix board --argjson minRpm '{"Fan 1":700,"Pump":400,"Missing":100}' \
    -f "$here/ipmi-sensors.jq"
}
sample='Fan 1   | 700 | RPM | ok
Pump | 0 | RPM | cr
Missing | na | RPM | ns
Air "in" | -1.5 | degrees C | ok
Battery | 3.3 | Volts | ok
+5V | 4.95 | volts | ok
-12V | -11.9 | Volts | ok
Unused | na | Volts | ns'
result=$(printf '%s\n' "$sample" | parse)
test "$result" = 'board_fan_rpm{fan="Fan 1"} 700
board_fan_rpm{fan="Pump"} 0
board_temperature_celsius{sensor="Air \"in\""} -1.5
board_voltage_volts{rail="Battery"} 3.3
board_voltage_volts{rail="+5V"} 4.95
board_voltage_volts{rail="-12V"} -11.9
board_fan_present{fan="Fan 1"} 1
board_fan_present{fan="Pump"} 1
board_fan_present{fan="Missing"} 0
board_fan_ok{fan="Fan 1"} 1
board_fan_ok{fan="Pump"} 0
board_fan_ok{fan="Missing"} 0'
without_voltage=$(printf '%s\n' "$sample" | grep -vi volts | parse)
test "$without_voltage" = "$(printf '%s\n' "$result" | grep -v board_voltage_volts)"
for bad in '' 'not a table' 'Ambient | 32 | degrees C | ok' "$sample
Pump | 1100 | RPM | ok" "$sample
Pump | na | RPM | ns" "$sample
Missing | 1200 | RPM | ok" "$sample
Battery | 3.25 | Volts | ok" "$sample
Invalid | -1 | RPM | ok"; do
  if printf '%s\n' "$bad" | parse >/dev/null 2>&1; then
    echo 'Invalid sensor list was accepted' >&2
    exit 1
  fi
done
echo 'Sensor fixtures passed'
