import type { PluginServerContext } from "@getpaseo/plugin/server";
import { syncJjWorkspaceBranch } from "./server/branch-state";
import { createWithJj, removeWithJj, restoreWithJj } from "./server/jj";

export default function contribute(server: PluginServerContext) {
  const disposeWorktreeManager = server.registerWorktreeManager({
    create: (request, { signal }) => createWithJj(request, signal),
    remove: (request, { signal }) => removeWithJj(request, signal),
    restore: (request, { signal }) => restoreWithJj(request, signal),
  });
  const disposeTurnHook = server.addHook("agent.turn.after", async ({ agent }, { signal }) => {
    try {
      await syncJjWorkspaceBranch(agent.cwd, { signal });
    } catch (error) {
      if (signal.aborted) return;
      console.error(`[jj-worktree] failed to report Git branch for ${agent.cwd}:`, error);
    }
  });
  return () => {
    disposeTurnHook();
    disposeWorktreeManager();
  };
}
