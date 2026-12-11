import type { PluginServerContext } from "@getpaseo/plugin/server";
import { createWithJj, removeWithJj, restoreWithJj } from "./server/jj";

export default function contribute(server: PluginServerContext) {
  return server.registerWorktreeManager({
    create: (request, { signal }) => createWithJj(request, signal),
    remove: (request, { signal }) => removeWithJj(request, signal),
    restore: (request, { signal }) => restoreWithJj(request, signal),
  });
}
