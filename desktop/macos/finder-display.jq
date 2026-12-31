# Read-only check for system_profiler SPDisplaysDataType -json. Avoid emitting
# display names, serial numbers, EDID or host identifiers in the report.
[.SPDisplaysDataType[]?.spdisplays_ndrvs[]? | {
  primary: (.spdisplays_main == "spdisplays_yes"),
  automaticBrightness: (
    if .spdisplays_ambient_brightness == "spdisplays_no" then "off"
    elif .spdisplays_ambient_brightness == "spdisplays_yes" then "on"
    else "unknown" end
  )
}] as $rows |
{expected: "off", displays: $rows} ,
($rows | length > 0 and all(.[]; .automaticBrightness == "off"))
