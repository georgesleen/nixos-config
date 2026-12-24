// OpenCode plugin: rejects shell commands that read decrypted sops secrets, and
// `grep` calls on a .env file, whose path no permission rule matches.
//
// `@guard@` is the secrets-guard-match.sh of features/claude: it takes the
// command as $1 and exits 0 to block it, 1 to allow it.
import { spawnSync } from "node:child_process"

export default {
  id: "secrets-guard",
  async setup(ctx) {
    await ctx.tool.hook("execute.before", (event) => {
      if (event.tool === "grep" && /(^|\/)\.env(\.[^/]*)?$/.test(event.input?.path ?? ""))
        throw new Error("Blocked: .env files hold credentials.")
      if (event.tool !== "shell") return
      const { status } = spawnSync("@guard@", [String(event.input?.command ?? "")])
      if (status === 1) return
      throw new Error(
        "Blocked: reading decrypted secrets is denied by policy. Ask the user to act on the secret value directly.",
      )
    })
  },
}
