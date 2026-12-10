// Runs a program through hs.task.runAsync and always resolves to
// {code, stdout, stderr}, so callers branch on an exit code the way the v1
// modules did with hs.execute.
//
// runAsync rejects on a non-zero exit, a launch failure ("launchFailed") or
// its timeout ("ETIMEDOUT"); the rejection carries exitCode/stdout/stderr when
// the program ran. A failure without an exit code becomes code -1, with the
// reason in stderr. The timeout keeps a stuck program from pinning a caller
// that waits on it (the agents menu refreshes only when no refresh is running).

const DEFAULT_TIMEOUT_S = 10

function run(bin, args, timeoutS) {
    const timeout = timeoutS || DEFAULT_TIMEOUT_S
    return hs.task.runAsync(bin, args, {timeout}).then(
        r => ({code: 0, stdout: r.stdout || "", stderr: r.stderr || ""}),
        e => ({
            code: typeof e.exitCode === "number" && e.reason !== "timeout" && e.reason !== "launchFailed"
                ? e.exitCode : -1,
            stdout: e.stdout || "",
            stderr: e.stderr || e.message || String(e),
        }))
}

module.exports = {run}
