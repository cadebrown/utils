const assert = require('node:assert/strict')
const vm = require('node:vm')
const fs = require('node:fs')
const path = require('node:path')
const now = Date.now()
const calls = []
let commands = [{name:'Other'}]
const values = [now, now - 1, now - 72*3600000, 0, 'invalid', now+3, now - 1]
let selection = values.map((_, i) => i)
const mock = {
  Date: {now: () => now}, itemLimit: 2, hours: 72, str: String,
  commands: () => commands, setCommands: x => { commands=x },
  config: (...args) => args.length === 1 ? 'History' : calls.push(args),
  ItemSelection: name => {
    assert.equal(name, 'History')
    return {selectAll() { return this }, itemsFormat() {return values},
      get length() { return selection.length },
      deselectIndexes(indices) { selection = selection.filter(i => !indices.includes(i)) },
      removeAll() { calls.push(selection) }}
  }
}
function run(name) { vm.runInNewContext(fs.readFileSync(path.join(__dirname, name), 'utf8'), mock) }
run('configure.js')
run('configure.js')
assert.deepEqual(Array.from(commands, c=>c.name), ['Workstation capture date','Other'])
assert.ok(commands[0].automatic)
assert.equal(calls[0][1], 2)
run('prune.js')
assert.deepEqual(calls.at(-1), [2,3,4,5,6])
