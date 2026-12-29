import { appHome, exec, focused, notify } from "herdr";
import { gv } from "./engine.js";
import { diffPane } from "./layout.js";
import { setHandoff, viewIn } from "./shared.js";
import { run } from "./telemetry.js";

// Capture the selected row before GitView's asynchronous preview catches up.
function open(v, cx) {
  const list = v.list?.();
  const row = list?.row();
  if (list && row?.kind !== "file") return v.flash.set("Select a changed file");
  const view = list ? list.viewFor(row) : v.view;
  if (!view?.path) return;
  if (view.on) return v.flash.set("DiffBandit requires a local Herdr space");
  const tab = v.tab(), space = list ? v.ctx?.space : v.space();
  if (!tab || !space) return v.flash.set("Open a Herdr tab first");
  const { root, path, section, commit, base } = view;
  const showing = viewIn(tab)?.showing ?? 0;
  const closeDiff = v.place.closesForHerdrNvim;
  const mods = `${appHome()}/mods`;

  cx.spawn(async () => {
    try {
      const pane = await exec(`${mods}/herdr-nvim/bin/herdr-nvim`, [
        "toggle", "--state", "open", "--ctx", JSON.stringify({ space, tab, cwd: root }),
      ]);
      if (pane.code !== 0) throw new Error(pane.stderr || "Could not open Herdr Neovim");
      const { terminal } = JSON.parse(pane.stdout);
      if (!terminal) throw new Error("No Neovim terminal for this tab");
      const result = await exec("/usr/bin/env", ["nvim", "-l", `${mods}/gitview/diffbandit.lua`,
        JSON.stringify({ space, tab, root, path, section, commit, base: base?.merge_base })]);
      if (result.code !== 0) throw new Error(result.stderr || "Could not open DiffBandit");

      // Mirror GitView's Enter handoff. Never replace a different tab's preview.
      if (focused()?.tab !== tab || (viewIn(tab)?.showing ?? 0) !== showing) return;
      run("pane.focus", { terminal });
      if (closeDiff) {
        setHandoff(tab, { root, path, section, commit: commit ?? null, on: null, line: 1, showing, at: Date.now(), seen: false });
        const preview = diffPane(tab);
        if (preview) run("pane.close", { pane: preview.pane });
      }
    } catch (error) {
      notify({ title: "DiffBandit", body: String(error.message ?? error), level: "error" });
    }
  });
}

export const diffBandit = { caps: ["D"], label: "DiffBandit", rank: 0.5, on: { D: open } };

// Below 36 columns the pager switches to unified rows. Allow horizontal scrolling instead.
const columns = (v) => Math.max(36, Math.floor(v.width / v.col) - 2);

export function previewHeader(v, rich) {
  if (rich || !v.diff.diffbandit || !v.view) return v.view;
  return { ...v.view, scope: `DiffBandit · ${v.view.scope}` };
}

export function resizeDiff(v, cx) {
  if (v.diff.diffbandit && v.diff.columns !== columns(v)) v.loadDiff(cx, { keep: true, quiet: true });
}

export async function previewDiff(v, args) {
  const view = v.view;
  if (view.on || view.section === "conflicts") return gv(args);
  const width = columns(v);
  // The native hash covers the file, not the pager's render width.
  if (v.diff.columns !== width && args.at(-2) === "--unless") args = args.slice(0, -2);
  try {
    const diff = await gv(args, ["nvim", "-l", `${appHome()}/mods/gitview-diff/preview.lua`,
      String(width), view.path, v.dark ? "dark" : "light"]);
    diff.columns = width;
    return diff;
  } catch {
    // The Neovim launcher may be unavailable, or the colored output too big for Herdr.
    return gv(args);
  }
}
