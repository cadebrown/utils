// CopyQ's scripting API runs inside the dedicated workstation session.
// Only replace our own command. Never inspect or change the default session.
var label = 'Workstation capture date'
var stamp = 'application/x-copyq-user-workstation-ms'
var existing = commands().filter(function (cmd) { return cmd.name !== label })
existing.unshift({
    name: label, enable: true, automatic: true,
    cmd: 'copyq: setData("' + stamp + '", String(Date.now()))'
})
setCommands(existing)
config('maxitems', itemLimit, 'check_selection', false, 'copy_selection', false,
       'copy_clipboard', false, 'activate_pastes', false, 'save_filter_history', false)
