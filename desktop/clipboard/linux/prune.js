// Work with an identity-stable selection. New clipboard entries can arrive
// between reading the timestamps and removing the expired entries.
var history = ItemSelection(config('clipboard_tab')).selectAll()
var ages = history.itemsFormat('application/x-copyq-user-workstation-ms')
var keep = []
var now = Date.now()
for (var i = 0; i < ages.length; ++i) {
    var at = Number(str(ages[i]))
    if (at > now - hours * 3600000 && at <= now && keep.length < itemLimit) keep.push(i)
}
history.deselectIndexes(keep)
if (history.length) history.removeAll()
