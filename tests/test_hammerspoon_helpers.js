// proc.run's exit-code mapping, with hs.task.runAsync (the process boundary)
// replaced.
const assert = require("node:assert/strict")

async function main() {
    let count = 0

    // proc.run: runAsync resolves on exit 0 and rejects otherwise.
    let outcome
    globalThis.hs = {task: {runAsync: () => outcome()}}
    const {run} = require("../hammerspoon/proc.js")
    const reject = fields => () => Promise.reject(Object.assign(new Error(fields.message || "failed"), fields))

    outcome = () => Promise.resolve({exitCode: 0, stdout: "out", stderr: ""})
    assert.deepEqual(await run("/bin/x", []), {code: 0, stdout: "out", stderr: ""}, "success")
    outcome = reject({exitCode: 2, stdout: "", stderr: "already off", reason: "exit"})
    assert.deepEqual(await run("/bin/x", []), {code: 2, stdout: "", stderr: "already off"}, "exit code kept")
    outcome = reject({message: "no such file", reason: "launchFailed", exitCode: -1})
    assert.equal((await run("/bin/x", [])).code, -1, "launch failure")
    assert.equal((await run("/bin/x", [])).stderr, "no such file", "launch failure says why")
    outcome = reject({code: "ETIMEDOUT", reason: "timeout", exitCode: 15, stderr: ""})
    assert.equal((await run("/bin/x", [])).code, -1, "timeout is not an exit code")
    count += 5
    delete globalThis.hs

    console.log(`PASS: ${count} Hammerspoon helper checks`)
}

main().catch(e => { console.error(e); process.exit(1) })
