import { existsSync, readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

const STATUS_KEY = "update-check";
const REGISTRY_TIMEOUT_MS = 8_000;
const SKILLS_CHECK_TIMEOUT_MS = 25_000;
const UPDATE_TIMEOUT_MS = 120_000;
const ANSI_PATTERN = /\x1B\[[0-?]*[ -/]*[@-~]/g;

interface NpmPackageSpec {
	name: string;
	pinnedVersion?: string;
}

interface PackageUpdate {
	kind: "npm";
	name: string;
	current: string;
	latest: string;
	pinned: boolean;
}

interface SkillUpdate {
	kind: "skill";
	name?: string;
	detail?: string;
}

type UpdateItem = PackageUpdate | SkillUpdate;

interface CheckReport {
	updates: UpdateItem[];
	errors: string[];
}

function getAgentDir(): string {
	const argv = process.argv;
	for (let i = 0; i < argv.length; i++) {
		if (argv[i] === "--agent-dir" && argv[i + 1]) {
			return argv[i + 1];
		}
		if (argv[i].startsWith("--agent-dir=")) {
			return argv[i].slice("--agent-dir=".length);
		}
	}
	return process.env.PI_CODING_AGENT_DIR || join(homedir(), ".pi", "agent");
}

function isOffline(): boolean {
	return process.env.PI_OFFLINE === "1" || process.argv.includes("--offline");
}

function parseNpmSource(source: string): NpmPackageSpec | null {
	if (!source.startsWith("npm:")) return null;
	const raw = source.slice(4).trim();
	if (!raw) return null;

	if (raw.startsWith("@")) {
		const slash = raw.indexOf("/");
		if (slash === -1) return null;
		const versionAt = raw.indexOf("@", slash + 1);
		if (versionAt === -1) return { name: raw };
		return {
			name: raw.slice(0, versionAt),
			pinnedVersion: raw.slice(versionAt + 1) || undefined,
		};
	}

	const versionAt = raw.indexOf("@");
	if (versionAt === -1) return { name: raw };
	return {
		name: raw.slice(0, versionAt),
		pinnedVersion: raw.slice(versionAt + 1) || undefined,
	};
}

function parseSemver(version: string): { core: [number, number, number]; prerelease: string } | null {
	const cleaned = version.trim().replace(/^v/, "").split("+")[0];
	const match = /^(\d+)\.(\d+)\.(\d+)(?:-(.+))?$/.exec(cleaned);
	if (!match) return null;
	return {
		core: [Number(match[1]), Number(match[2]), Number(match[3])],
		prerelease: match[4] ?? "",
	};
}

function isNewerVersion(current: string, latest: string): boolean {
	if (current === latest) return false;
	const cur = parseSemver(current);
	const lat = parseSemver(latest);
	if (!cur || !lat) return current !== latest;

	for (let i = 0; i < 3; i++) {
		if (lat.core[i] !== cur.core[i]) return lat.core[i] > cur.core[i];
	}
	// Stable release is newer than a prerelease of the same core version.
	if (cur.prerelease && !lat.prerelease) return true;
	if (!cur.prerelease && lat.prerelease) return false;
	return lat.prerelease > cur.prerelease;
}

function readNpmPackages(agentDir: string): NpmPackageSpec[] {
	const settingsPath = join(agentDir, "settings.json");
	if (!existsSync(settingsPath)) return [];
	const parsed = JSON.parse(readFileSync(settingsPath, "utf8")) as {
		packages?: Array<string | { source?: string }>;
	};
	if (!Array.isArray(parsed.packages)) return [];

	const specs: NpmPackageSpec[] = [];
	const seen = new Set<string>();
	for (const entry of parsed.packages) {
		const source = typeof entry === "string" ? entry : entry?.source;
		if (typeof source !== "string") continue;
		const spec = parseNpmSource(source);
		if (!spec || seen.has(spec.name)) continue;
		seen.add(spec.name);
		specs.push(spec);
	}
	return specs;
}

function readInstalledNpmVersion(agentDir: string, pkgName: string): string | undefined {
	const pkgJsonPath = join(agentDir, "npm", "node_modules", ...pkgName.split("/"), "package.json");
	if (!existsSync(pkgJsonPath)) return undefined;
	try {
		const pkg = JSON.parse(readFileSync(pkgJsonPath, "utf8")) as { version?: string };
		return typeof pkg.version === "string" ? pkg.version : undefined;
	} catch {
		return undefined;
	}
}

async function checkNpmPackages(agentDir: string, signal: AbortSignal): Promise<CheckReport> {
	const updates: PackageUpdate[] = [];
	const errors: string[] = [];

	let specs: NpmPackageSpec[];
	try {
		specs = readNpmPackages(agentDir);
	} catch (err) {
		return { updates, errors: [`settings.json: ${err instanceof Error ? err.message : String(err)}`] };
	}

	const results = await Promise.allSettled(
		specs.map(async (spec) => {
			const current = readInstalledNpmVersion(agentDir, spec.name) ?? spec.pinnedVersion;
			if (!current) return null;

			const res = await fetch(`https://registry.npmjs.org/${spec.name}/latest`, {
				signal: AbortSignal.any([signal, AbortSignal.timeout(REGISTRY_TIMEOUT_MS)]),
				headers: { accept: "application/vnd.npm.install-v1+json, application/json" },
			});
			if (!res.ok) {
				throw new Error(`${spec.name}: registry HTTP ${res.status}`);
			}
			const body = (await res.json()) as { version?: string };
			if (typeof body.version !== "string") return null;

			if (isNewerVersion(current, body.version)) {
				return {
					kind: "npm" as const,
					name: spec.name,
					current,
					latest: body.version,
					pinned: Boolean(spec.pinnedVersion),
				};
			}
			return null;
		}),
	);

	for (const result of results) {
		if (result.status === "fulfilled") {
			if (result.value) updates.push(result.value);
		} else if (!signal.aborted) {
			errors.push(result.reason instanceof Error ? result.reason.message : String(result.reason));
		}
	}

	return { updates, errors };
}

function readLockedGlobalSkills(): string[] {
	const lockPath = join(homedir(), ".agents", ".skill-lock.json");
	if (!existsSync(lockPath)) return [];
	try {
		const lock = JSON.parse(readFileSync(lockPath, "utf8")) as { skills?: Record<string, unknown> };
		return lock.skills && typeof lock.skills === "object" ? Object.keys(lock.skills) : [];
	} catch {
		return [];
	}
}

async function checkGlobalSkills(pi: ExtensionAPI, signal: AbortSignal): Promise<CheckReport> {
	const lockedSkills = readLockedGlobalSkills();
	if (lockedSkills.length === 0) return { updates: [], errors: [] };

	const res = await pi.exec("env", ["DISABLE_TELEMETRY=1", "npx", "-y", "skills", "check"], {
		signal,
		timeout: SKILLS_CHECK_TIMEOUT_MS,
	});

	if (signal.aborted) return { updates: [], errors: [] };
	if (res.code === 0) return { updates: [], errors: [] };

	const output = `${res.stdout}\n${res.stderr}`.replace(ANSI_PATTERN, "");
	if (res.code === 1) {
		const matched = lockedSkills.filter((name) => output.includes(name));
		if (matched.length > 0) {
			return {
				updates: matched.map((name) => ({ kind: "skill", name })),
				errors: [],
			};
		}
		return {
			updates: [{ kind: "skill", detail: "global skills have updates" }],
			errors: [],
		};
	}

	const summary = output.trim().split("\n").slice(-1)[0] || `exit ${res.code}`;
	return { updates: [], errors: [`skills check: ${summary}`] };
}

function formatUpdateLine(item: UpdateItem): string {
	if (item.kind === "npm") {
		const suffix = item.pinned ? " (pinned)" : "";
		return `${item.name}: ${item.current} -> ${item.latest}${suffix}`;
	}
	return item.name ? `skill:${item.name} (update available)` : `skills (${item.detail ?? "update available"})`;
}

function formatNotification(updates: UpdateItem[]): string {
	const lines = updates.map((item) => `  ${formatUpdateLine(item)}`);
	return `Updates available:\n${lines.join("\n")}\nRun /updates to update selected items.`;
}

function updateFooterStatus(ctx: ExtensionContext, count: number): void {
	if (count > 0) {
		ctx.ui.setStatus(STATUS_KEY, `↑ ${count} update${count === 1 ? "" : "s"} (/updates)`);
	} else {
		ctx.ui.setStatus(STATUS_KEY, undefined);
	}
}

export default function updateCheckExtension(pi: ExtensionAPI) {
	let activeController: AbortController | null = null;
	let disposed = false;

	async function runCheck(signal: AbortSignal): Promise<CheckReport> {
		const agentDir = getAgentDir();
		const [npmReport, skillsReport] = await Promise.all([
			checkNpmPackages(agentDir, signal),
			checkGlobalSkills(pi, signal),
		]);
		return {
			updates: [...npmReport.updates, ...skillsReport.updates],
			errors: [...npmReport.errors, ...skillsReport.errors],
		};
	}

	pi.on("session_start", (event, ctx) => {
		disposed = false;
		if (event.reason !== "startup" || ctx.mode !== "tui" || isOffline()) return;

		activeController?.abort();
		const controller = new AbortController();
		activeController = controller;

		void runCheck(controller.signal)
			.then((report) => {
				if (disposed || controller.signal.aborted) return;
				updateFooterStatus(ctx, report.updates.length);
				if (report.updates.length > 0) {
					ctx.ui.notify(formatNotification(report.updates), "warning");
				}
			})
			.catch(() => {
				// Startup check is best-effort and stays silent on network errors.
			})
			.finally(() => {
				if (activeController === controller) activeController = null;
			});
	});

	pi.on("session_shutdown", () => {
		disposed = true;
		activeController?.abort();
		activeController = null;
	});

	pi.registerCommand("updates", {
		description: "Check Pi packages and global skills for updates and update selected items",
		handler: async (_args, ctx) => {
			if (isOffline()) {
				ctx.ui.notify("Offline mode is active; skipping update check.", "warning");
				return;
			}

			const controller = new AbortController();
			ctx.ui.setStatus(STATUS_KEY, "Checking updates...");
			let report: CheckReport;
			try {
				report = await runCheck(controller.signal);
			} catch (err) {
				ctx.ui.setStatus(STATUS_KEY, undefined);
				ctx.ui.notify(`Update check failed: ${err instanceof Error ? err.message : String(err)}`, "error");
				return;
			}

			updateFooterStatus(ctx, report.updates.length);

			if (report.errors.length > 0) {
				ctx.ui.notify(`Some checks failed:\n  ${report.errors.join("\n  ")}`, "warning");
			}

			if (report.updates.length === 0) {
				if (report.errors.length === 0) {
					ctx.ui.notify("All Pi packages and global skills are up to date.", "info");
				}
				return;
			}

			let remaining = [...report.updates];
			let updatedAny = false;
			const agentDir = getAgentDir();
			const agentDirArgs = process.env.PI_CODING_AGENT_DIR || process.argv.some((a) => a.startsWith("--agent-dir"))
				? ["--agent-dir", agentDir]
				: [];

			while (remaining.length > 0) {
				const labels = remaining.map(formatUpdateLine);
				const selected = await ctx.ui.select(
					"Select an item to update (pinned packages re-pin to the new version):",
					[...labels, "Done"],
				);
				if (!selected || selected === "Done") break;

				const idx = labels.indexOf(selected);
				if (idx === -1) break;
				const item = remaining[idx];

				ctx.ui.setStatus(STATUS_KEY, `Updating ${item.kind === "npm" ? item.name : item.name ?? "skills"}...`);

				let res;
				if (item.kind === "npm") {
					const cmdArgs = item.pinned
						? [...agentDirArgs, "install", `npm:${item.name}@${item.latest}`]
						: [...agentDirArgs, "update", `npm:${item.name}`];
					res = await pi.exec("pi", cmdArgs, { timeout: UPDATE_TIMEOUT_MS });
				} else {
					const cmdArgs = [
						"DISABLE_TELEMETRY=1",
						"npx",
						"-y",
						"skills",
						"update",
						...(item.name ? [item.name] : []),
						"-g",
						"-y",
					];
					res = await pi.exec("env", cmdArgs, { timeout: UPDATE_TIMEOUT_MS });
				}

				if (res.code === 0) {
					updatedAny = true;
					remaining = remaining.filter((_, i) => i !== idx);
					ctx.ui.notify(`Updated ${formatUpdateLine(item)}`, "info");
				} else {
					const detail = `${res.stderr}\n${res.stdout}`.replace(ANSI_PATTERN, "").trim().split("\n").slice(-3).join("\n");
					ctx.ui.notify(`Failed to update ${item.name ?? "skills"}:\n${detail || `exit ${res.code}`}`, "error");
				}

				updateFooterStatus(ctx, remaining.length);
			}

			if (updatedAny) {
				const reload = await ctx.ui.confirm("Reload Pi?", "Reload now to activate updated packages/skills?");
				if (reload) {
					await ctx.reload();
					return;
				}
			}
		},
	});
}
