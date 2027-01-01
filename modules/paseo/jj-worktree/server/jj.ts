import { existsSync, realpathSync } from "node:fs";
import { mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { basename, dirname, join, resolve } from "node:path";
import {
  execCommand,
  type PluginWorktreeCreateInput,
  type PluginWorktreeCreateResult,
  type PluginWorktreeRemoveRequest,
  type PluginWorktreeRemoveResult,
  type PluginWorktreeRestoreRequest,
  type PluginWorktreeRestoreResult,
} from "@getpaseo/plugin/server";

const MAX_OUTPUT_BYTES = 16 * 1024 * 1024;
const CREATED_BRANCH_FILE = "paseo-jj-created-branch";

interface JjWorkspace {
  name: string;
  root: string;
}

type GitOptions = {
  signal?: AbortSignal;
  untrusted?: boolean;
};

function commandDetail(error: unknown): string {
  if (error && typeof error === "object") {
    const record = error as { stderr?: unknown; stdout?: unknown; message?: unknown };
    if (typeof record.stderr === "string" && record.stderr.trim()) return record.stderr.trim();
    if (typeof record.stdout === "string" && record.stdout.trim()) return record.stdout.trim();
    if (typeof record.message === "string") return record.message;
  }
  return String(error);
}

async function runJj(args: string[], cwd: string, signal?: AbortSignal) {
  try {
    return await execCommand("jj", ["--no-pager", "--color=never", ...args], {
      cwd,
      signal,
      maxBuffer: MAX_OUTPUT_BYTES,
    });
  } catch (error) {
    throw new Error(`jj ${args.join(" ")} failed: ${commandDetail(error)}`, { cause: error });
  }
}

async function runGit(args: string[], cwd: string, options: GitOptions = {}) {
  const prefix = options.untrusted ? ["-c", "core.hooksPath=/dev/null"] : [];
  try {
    return await execCommand("git", [...prefix, ...args], {
      cwd,
      signal: options.signal,
      maxBuffer: MAX_OUTPUT_BYTES,
    });
  } catch (error) {
    throw new Error(`git ${args.join(" ")} failed: ${commandDetail(error)}`, { cause: error });
  }
}

function canonicalPath(path: string): string {
  try {
    return realpathSync(path);
  } catch {
    try {
      return join(realpathSync(dirname(path)), basename(path));
    } catch {
      return resolve(path);
    }
  }
}

function samePath(left: string, right: string): boolean {
  return canonicalPath(left) === canonicalPath(right);
}

function isJjRepo(repoRoot: string): boolean {
  return existsSync(join(repoRoot, ".jj"));
}

async function listWorkspaces(cwd: string, signal?: AbortSignal): Promise<JjWorkspace[]> {
  const { stdout } = await runJj(
    ["workspace", "list", "--ignore-working-copy", "-T", 'name ++ "\\t" ++ root ++ "\\n"'],
    cwd,
    signal,
  );
  return stdout
    .split(/\r?\n/)
    .filter((line) => line.includes("\t"))
    .map((line) => {
      const separator = line.indexOf("\t");
      return {
        name: line.slice(0, separator),
        root: line.slice(separator + 1).trimEnd(),
      };
    });
}

function workspaceName(path: string, existing: readonly JjWorkspace[]): string {
  const candidate = basename(resolve(path));
  const base =
    candidate.replace(/[^A-Za-z0-9._-]+/g, "-").replace(/^[-.]+|[-.]+$/g, "") || "worktree";
  const names = new Set(existing.map((workspace) => workspace.name));
  if (!names.has(base)) return base;
  let suffix = 2;
  while (names.has(`${base}-${suffix}`)) suffix += 1;
  return `${base}-${suffix}`;
}

async function resolveCommit(
  repoRoot: string,
  ref: string,
  signal?: AbortSignal,
): Promise<string> {
  const { stdout } = await runGit(["rev-parse", "--verify", `${ref}^{commit}`], repoRoot, {
    signal,
  });
  return stdout.trim();
}

async function hasLocalBranch(
  repoRoot: string,
  branch: string,
  signal?: AbortSignal,
): Promise<boolean> {
  const ref = `refs/heads/${branch}`;
  const { stdout } = await runGit(["for-each-ref", "--format=%(refname)", ref], repoRoot, {
    signal,
  });
  return stdout.trim().split(/\r?\n/).includes(ref);
}

async function isBranchCheckedOut(
  repoRoot: string,
  branch: string,
  signal?: AbortSignal,
): Promise<boolean> {
  const ref = `refs/heads/${branch}`;
  const { stdout } = await runGit(["worktree", "list", "--porcelain"], repoRoot, { signal });
  return stdout.split(/\r?\n/).some((line) => line === `branch ${ref}`);
}

async function uniqueBranchName(
  repoRoot: string,
  desired: string,
  fallback: string | undefined,
  signal?: AbortSignal,
): Promise<string> {
  const desiredExists = await hasLocalBranch(repoRoot, desired, signal);
  const base = desiredExists && fallback && fallback !== desired ? fallback : desired;
  if (!(await hasLocalBranch(repoRoot, base, signal))) return base;
  let suffix = 2;
  while (await hasLocalBranch(repoRoot, `${base}-${suffix}`, signal)) suffix += 1;
  return `${base}-${suffix}`;
}

async function createdBranchFile(worktreePath: string, signal?: AbortSignal): Promise<string> {
  const { stdout } = await runGit(["rev-parse", "--absolute-git-dir"], worktreePath, { signal });
  return join(stdout.trim(), CREATED_BRANCH_FILE);
}

async function forgetWorkspace(repoRoot: string, name: string, signal?: AbortSignal) {
  await runJj(["workspace", "forget", name], repoRoot, signal);
}

async function addJjWorkspace(
  repoRoot: string,
  path: string,
  revision: string,
  signal?: AbortSignal,
): Promise<string> {
  const existing = await listWorkspaces(repoRoot, signal);
  const remaining: JjWorkspace[] = [];
  for (const workspace of existing) {
    if (
      samePath(workspace.root, path) &&
      !existsSync(path) &&
      !samePath(workspace.root, repoRoot)
    ) {
      // A previous workspace at this path was deleted outside Paseo. Forget the
      // stale record so the path can be reused.
      await forgetWorkspace(repoRoot, workspace.name, signal);
    } else {
      remaining.push(workspace);
    }
  }

  const name = workspaceName(path, remaining);
  await runJj(
    ["workspace", "add", path, "--name", name, "--revision", revision, "--colocate"],
    repoRoot,
    signal,
  );
  return name;
}

async function cleanupJjWorkspace(
  repoRoot: string,
  path: string,
  name: string | null,
  createdBranch: string | null,
  untrusted: boolean,
) {
  if (name) {
    await forgetWorkspace(repoRoot, name).catch(() => {});
  } else {
    const existing = await listWorkspaces(repoRoot).catch(() => []);
    const workspace = existing.find((entry) => samePath(entry.root, path));
    if (workspace && !samePath(workspace.root, repoRoot)) {
      await forgetWorkspace(repoRoot, workspace.name).catch(() => {});
    }
  }
  if (createdBranch) {
    await runGit(["branch", "-D", "--", createdBranch], repoRoot, { untrusted }).catch(() => {});
  }
  await rm(path, { recursive: true, force: true });
}

type CheckoutBranch =
  | { action: "create"; name: string }
  | { action: "checkout"; name: string }
  | { action: "detached" };

async function createCheckout(options: {
  repoRoot: string;
  path: string;
  revision: string;
  branch: CheckoutBranch;
  untrusted: boolean;
  signal: AbortSignal;
  recordCreatedBranch: boolean;
}): Promise<string> {
  const { repoRoot, path, revision, branch, untrusted, signal } = options;
  if (existsSync(path)) {
    throw new Error(`Destination already exists: ${path}`);
  }

  let workspaceName: string | null = null;
  let createdBranch: string | null = null;
  try {
    await mkdir(dirname(path), { recursive: true });
    workspaceName = await addJjWorkspace(repoRoot, path, revision, signal);
    if (!existsSync(path)) {
      throw new Error(`jj workspace add did not create ${path}`);
    }

    if (branch.action === "create") {
      await runGit(["checkout", "-b", branch.name], path, { signal, untrusted });
      createdBranch = branch.name;
    } else if (branch.action === "checkout") {
      await runGit(["checkout", branch.name], path, { signal, untrusted });
    }

    if (createdBranch && options.recordCreatedBranch) {
      const file = await createdBranchFile(path, signal);
      await writeFile(file, createdBranch, { flag: "wx" });
    }
    return path;
  } catch (error) {
    await cleanupJjWorkspace(repoRoot, path, workspaceName, createdBranch, untrusted);
    throw error;
  }
}

async function changeRequestHeadSha(
  request: PluginWorktreeCreateInput,
  signal: AbortSignal,
): Promise<string | undefined> {
  if (request.kind !== "checkout-change-request" && request.kind !== "checkout-github-pr") {
    return undefined;
  }
  if (request.headSha) return request.headSha;
  const number =
    request.kind === "checkout-github-pr"
      ? request.githubPrNumber
      : request.changeRequestNumber;
  try {
    return await resolveCommit(request.repoRoot, `refs/paseo/change-requests/${number}`, signal);
  } catch {
    return undefined;
  }
}

export async function createWithJj(
  request: PluginWorktreeCreateInput,
  signal: AbortSignal,
): Promise<PluginWorktreeCreateResult | undefined> {
  const { repoRoot, path, untrusted } = request;
  if (!isJjRepo(repoRoot)) return undefined;

  switch (request.kind) {
    case "branch-off": {
      const revision = await resolveCommit(repoRoot, request.startPoint ?? request.baseRef, signal);
      const branch = await uniqueBranchName(repoRoot, request.branch, request.slug, signal);
      await createCheckout({
        repoRoot,
        path,
        revision,
        branch: { action: "create", name: branch },
        untrusted,
        signal,
        recordCreatedBranch: true,
      });
      return { type: "created", path };
    }
    case "checkout-branch": {
      const revision = await resolveCommit(repoRoot, `refs/heads/${request.branch}`, signal);
      const checkedOut = await isBranchCheckedOut(repoRoot, request.branch, signal);
      const branch = checkedOut
        ? await uniqueBranchName(repoRoot, request.branch, undefined, signal)
        : request.branch;
      await createCheckout({
        repoRoot,
        path,
        revision,
        branch: { action: checkedOut ? "create" : "checkout", name: branch },
        untrusted,
        signal,
        recordCreatedBranch: checkedOut,
      });
      return { type: "created", path };
    }
    case "checkout-change-request":
    case "checkout-github-pr": {
      const revision = await changeRequestHeadSha(request, signal);
      if (!revision) return undefined;
      const branch = await uniqueBranchName(repoRoot, request.branch, request.slug, signal);
      await createCheckout({
        repoRoot,
        path,
        revision,
        branch: { action: "create", name: branch },
        untrusted,
        signal,
        recordCreatedBranch: true,
      });
      return { type: "created", path };
    }
  }
}

export async function removeWithJj(
  request: PluginWorktreeRemoveRequest,
  signal: AbortSignal,
): Promise<PluginWorktreeRemoveResult | undefined> {
  const { path, branch, reason, untrusted } = request;
  let repoRoot = request.repoRoot;
  if (!repoRoot && existsSync(path)) {
    try {
      const { stdout } = await runJj(["root"], path, signal);
      repoRoot = stdout.trim();
    } catch {
      repoRoot = null;
    }
  }
  if (!repoRoot || !isJjRepo(repoRoot)) return undefined;

  let createdBranch: string | null = null;
  if (reason === "rollback" && branch && existsSync(path)) {
    try {
      const file = await createdBranchFile(path, signal);
      const recorded = (await readFile(file, "utf8")).trim();
      if (recorded === branch) createdBranch = recorded;
    } catch {
      // The marker only exists when this plugin created the branch.
    }
  }

  const workspaces = await listWorkspaces(repoRoot, signal).catch(() => []);
  const workspace = workspaces.find((entry) => samePath(entry.root, path));
  if (workspace && !samePath(workspace.root, repoRoot)) {
    await forgetWorkspace(repoRoot, workspace.name, signal).catch((error) => {
      console.error(`[jj-worktree] failed to forget workspace ${workspace.name}:`, error);
    });
  }

  await rm(path, { recursive: true, force: true });

  if (createdBranch) {
    await runGit(["branch", "-D", "--", createdBranch], repoRoot, { signal, untrusted }).catch(
      () => {},
    );
    await runJj(["bookmark", "delete", createdBranch], repoRoot).catch(() => {});
  }

  return { type: "removed" };
}

export async function restoreWithJj(
  request: PluginWorktreeRestoreRequest,
  signal: AbortSignal,
): Promise<PluginWorktreeRestoreResult | undefined> {
  const { repoRoot, path, target, untrusted } = request;
  if (!isJjRepo(repoRoot)) return undefined;
  if (existsSync(path)) {
    throw new Error(`Destination already exists: ${path}`);
  }

  if (target.type === "commit") {
    const revision = await resolveCommit(repoRoot, target.commit, signal);
    await createCheckout({
      repoRoot,
      path,
      revision,
      branch: { action: "detached" },
      untrusted,
      signal,
      recordCreatedBranch: false,
    });
    return { type: "restored", path };
  }

  if (target.type === "branch") {
    const revision = await resolveCommit(repoRoot, `refs/heads/${target.branch}`, signal);
    await createCheckout({
      repoRoot,
      path,
      revision,
      branch: { action: "checkout", name: target.branch },
      untrusted,
      signal,
      recordCreatedBranch: false,
    });
    return { type: "restored", path };
  }

  const baseRef = target.baseRef ?? request.baseRef;
  if (!baseRef) return undefined;
  const revision = await resolveCommit(repoRoot, baseRef, signal);
  await createCheckout({
    repoRoot,
    path,
    revision,
    branch: { action: "create", name: target.branch },
    untrusted,
    signal,
    recordCreatedBranch: true,
  });
  return { type: "restored", path };
}
