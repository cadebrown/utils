# Read ipmitool sensor list output as one string. A missing tachometer is
# different from a stopped fan, which reports a real zero.
def trim: gsub("^\\s+|\\s+$"; "");
def readings($unit; $required):
  [split("\n")[] | split("|") | map(trim)
   | select(length >= 4 and .[0] != "" and (.[2] | ascii_downcase) == $unit)
   | {key: .[0], value: .[1]}]
  | if (unique_by(.key) | length) != length then error("ambiguous sensor name") else . end
  | map(select(.value | test("^-?[0-9]+([.][0-9]+)?$")) | .value |= tonumber)
  | if $required and length == 0 then error("missing " + $unit + " readings") else from_entries end;

if ($prefix | test("^[a-zA-Z_][a-zA-Z0-9_]*$") | not) then error("invalid metric prefix")
elif ($minRpm | type) != "object" or any($minRpm[]; type != "number" or . < 0) then error("invalid fan minimum")
else
  readings("rpm"; true) as $rpm | readings("degrees c"; true) as $temps
  | readings("volts"; false) as $volts
  | if any($rpm[]; . < 0) then error("negative fan speed") else . end
  | ($rpm | to_entries[] | "\($prefix)_fan_rpm{fan=\(.key | @json)} \(.value)"),
    ($temps | to_entries[] | "\($prefix)_temperature_celsius{sensor=\(.key | @json)} \(.value)"),
    ($volts | to_entries[] | "\($prefix)_voltage_volts{rail=\(.key | @json)} \(.value)"),
    ($minRpm | to_entries[] |
      "\($prefix)_fan_present{fan=\(.key | @json)} \(if $rpm[.key] != null then 1 else 0 end)"),
    ($minRpm | to_entries[] |
      "\($prefix)_fan_ok{fan=\(.key | @json)} \(if $rpm[.key] != null and $rpm[.key] >= .value then 1 else 0 end)")
end
