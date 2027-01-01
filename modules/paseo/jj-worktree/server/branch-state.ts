import { existsSync } from "node:fs";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { execCommand } from "@getpaseo/plugin/server";

const MAX_OUTPUT_BYTES = 4 * 1024 * 1024;
const CREATED_BRANCH_FILE = "paseo-jj-created-branch";

interface WorktreeMetadata {
  baseRefName?: unknown;
  worktreeManagerPluginId?: unknown;
}

interface LocalBranch {
  name: string;
  ref: string;
  objectName: string;
  upstream: string;
}

type BranchSyncOptions = {
  signal?: AbortSignal;
};

async function runGit(args: string[], cwd: string, signal?: AbortSignal) {
  const { stdout } = await execCommand("git", args, {
    cwd,
    signal,
    maxBuffer: MAX_OUTPUT_BYTES,
  });
  return stdout;
}

async function readWorktreeMetadata(gitDir: string): Promise<WorktreeMetadata | null> {
  try {
    const raw = await readFile(join(gitDir, "paseo", "worktree.json"), "utf8");
    const parsed: unknown = JSON.parse(raw);
    return parsed && typeof parsed === "object" ? (parsed as WorktreeMetadata) : null;
  } catch {
    return null;
  }
}

async function readCreatedBranch(gitDir: string): Promise<string | null> {
  try {
    const branch = (await readFile(join(gitDir, CREATED_BRANCH_FILE), "utf8")).trim();
    return branch.length > 0 ? branch : null;
  } catch {
    return null;
  }
}

function parseBranches(stdout: string): LocalBranch[] {
  const branches: LocalBranch[] = [];
  for (const line of stdout.split(/\r?\n/)) {
    if (!line) continue;
    const [ref = "", objectName = "", upstream = "", name = ""] = line.split("\0");
    if (!ref.startsWith("refs/heads/") || !objectName || !name) continue;
    branches.push({ ref, objectName, upstream, name });
  }
  return branches;
}

async function checkedOutBranchRefs(cwd: string, signal?: AbortSignal): Promise<Set<string>> {
  const stdout = await runGit(["worktree", "list", "--porcelain"], cwd, signal);
  const refs = new Set<string>();
  for (const line of stdout.split(/\r?\n/)) {
    if (line.startsWith("branch ")) {
      refs.add(line.slice("branch ".length).trim());
    }
  }
  return refs;
}

function chooseBranch(input: {
  branches: readonly LocalBranch[];
  headSha: string;
  createdBranch: string | null;
  baseRefName: string | null;
  checkedOutByOtherWorktrees: ReadonlySet<string>;
  pushedBranches: ReadonlySet<string>;
}): LocalBranch | null {
  const excluded = new Set(["main", "master", input.baseRefName ?? ""].filter(Boolean));
  const candidates = input.branches.filter((branch) => {
    return (
      branch.objectName === input.headSha &&
      !excluded.has(branch.name) &&
      !input.checkedOutByOtherWorktrees.has(branch.ref)
    );
  });
  if (candidates.length === 0) return null;

  const score = (branch: LocalBranch): number => {
    let value = 0;
    if (input.pushedBranches.has(branch.name)) value += 1000;
    if (branch.upstream) value += 100;
    if (input.createdBranch === branch.name) value += 10;
    return value;
  };

  candidates.sort((left, right) => {
    const delta = score(right) - score(left);
    return delta !== 0 ? delta : left.name.localeCompare(right.name);
  });
  return candidates[0] ?? null;
}

/**
 * Make Git report a branch for a jj-managed Paseo worktree.
 *
 * Colocated jj workspaces keep Git HEAD detached, even when a jj bookmark (and
 * therefore a Git branch) points at the same commit. Paseo uses the checked-out
 * Git branch to discover pull requests, so check out the bookmark branch that
 * matches the detached HEAD without touching the working tree.
 */
export async function syncJjWorkspaceBranch(
  cwd: string,
  options: BranchSyncOptions = {},
): Promise<void> {
  const { signal } = options;
  if (!existsSync(cwd)) return;

  const [rootStdout, gitDirStdout] = await Promise.all([
    runGit(["rev-parse", "--show-toplevel"], cwd, signal),
    runGit(["rev-parse", "--absolute-git-dir"], cwd, signal),
  ]);
  const root = rootStdout.trim();
  const gitDir = gitDirStdout.trim();
  if (!root || !gitDir || !existsSync(join(root, ".jj"))) return;

  const metadata = await readWorktreeMetadata(gitDir);
  if (metadata?.worktreeManagerPluginId !== "jj-worktree") return;

  const currentBranch = (await runGit(["rev-parse", "--abbrev-ref", "HEAD"], root, signal)).trim();
  if (currentBranch && currentBranch !== "HEAD") return;

  const headSha = (await runGit(["rev-parse", "--verify", "HEAD^{commit}"], root, signal)).trim();
  if (!/^[0-9a-f]{40,64}$/i.test(headSha)) return;

  const [branchesStdout, createdBranch, remoteNamesStdout, remoteRefsStdout, checkedOutRefs] =
    await Promise.all([
      runGit(
        [
          "for-each-ref",
          "--format=%(refname)%00%(objectname)%00%(upstream:short)%00%(refname:short)",
          "refs/heads",
        ],
        root,
        signal,
      ),
      readCreatedBranch(gitDir),
      runGit(["remote"], root, signal),
      runGit(["for-each-ref", "--format=%(refname)", "refs/remotes"], root, signal),
      checkedOutBranchRefs(root, signal),
    ]);

  const remoteNames = remoteNamesStdout
    .split(/\r?\n/)
    .map((name) => name.trim())
    .filter(Boolean);
  const remoteRefs = remoteRefsStdout
    .split(/\r?\n/)
    .map((ref) => ref.trim())
    .filter(Boolean);
  const pushedBranches = new Set<string>();
  for (const remote of remoteNames) {
    const prefix = `refs/remotes/${remote}/`;
    for (const ref of remoteRefs) {
      if (ref.startsWith(prefix)) {
        pushedBranches.add(ref.slice(prefix.length));
      }
    }
  }

  const branches = parseBranches(branchesStdout);
  const branch = chooseBranch({
    branches,
    headSha,
    createdBranch,
    baseRefName: typeof metadata.baseRefName === "string" ? metadata.baseRefName : null,
    checkedOutByOtherWorktrees: checkedOutRefs,
    pushedBranches,
  });
  if (!branch) return;

  await runGit(["checkout", "--quiet", branch.name], root, signal);
}
