import QtQuick
import Quickshell
import Quickshell.Io

// Shared by the element and the panel: how much of the Claude Pro / Max limits is left.
// Reads Claude Code's login (~/.claude/.credentials.json) and asks the endpoint behind Claude
// Code's /usage. The token is only read, never refreshed: a refresh rotates it and would log
// Claude Code out. Claude Code itself writes a fresh one whenever it runs.
// Power: nothing here runs on its own. refresh() is called when the element comes on screen
// (at most every 5 min), when the panel opens (at most every 60 s) and by the refresh button.
QtObject {
  id: s
  required property var api

  readonly property string credFile: (Quickshell.env("CLAUDE_CONFIG_DIR") || Quickshell.env("HOME") + "/.claude")
    + "/.credentials.json"
  readonly property string url: "https://api.anthropic.com/api/oauth/usage"

  // Settings (the panel's gear)
  readonly property string show: api.settings.show ?? "5 hours"   // "5 hours" / "Weekly" / "Both"
  readonly property int warnAt: api.settings.warnAt ?? 20          // % left at or below which it turns red

  // Each window: { used: 0–100, resetsAt: ms since epoch (0: unknown) } or null.
  property var five: null
  property var week: null
  property string plan: ""          // "max" / "pro" / …
  property double updatedAt: 0      // last successful read
  property double triedAt: 0
  property bool busy: false
  property string error: ""         // "" | "login" (no credentials) | "expired" | "failed"
  property bool settingsOpen: false
  readonly property bool hasData: five !== null || week !== null

  // Percent left of a window at `now`; a window whose reset time has passed is full again.
  function left(w, now) {
    if (!w) return -1;
    if (w.resetsAt && now >= w.resetsAt) return 100;
    return Math.max(0, Math.min(100, Math.round(100 - w.used)));
  }
  function low(pct) { return pct >= 0 && pct <= warnAt; }

  property FileView creds: FileView {
    path: s.credFile
    blockLoading: true
    printErrors: false
  }

  function parseWindow(w) {
    if (!w || typeof w.utilization !== "number") return null;
    const t = w.resets_at ? Date.parse(w.resets_at) : 0;
    return { used: w.utilization, resetsAt: isNaN(t) ? 0 : t };
  }

  // maxAge (ms): skip when the last try is younger than this. No argument: always fetch.
  function refresh(maxAge) {
    if (busy) return;
    if (maxAge !== undefined && Date.now() - triedAt < maxAge) return;
    triedAt = Date.now();
    creds.reload();
    let o = null;
    try { o = JSON.parse(creds.text())?.claudeAiOauth ?? null; } catch (e) {}
    if (!o?.accessToken) { error = "login"; return; }
    if (o.subscriptionType) plan = o.subscriptionType;
    if (o.expiresAt && Date.now() >= o.expiresAt) { error = "expired"; return; }

    busy = true;
    const x = new XMLHttpRequest();
    x.open("GET", url);
    x.setRequestHeader("Authorization", "Bearer " + o.accessToken);
    x.setRequestHeader("anthropic-beta", "oauth-2025-04-20");
    x.onreadystatechange = () => {
      if (x.readyState !== XMLHttpRequest.DONE) return;
      s.busy = false;
      if (x.status === 401) { s.error = "expired"; return; }
      let j = null;
      try { j = JSON.parse(x.responseText); } catch (e) {}
      const f = s.parseWindow(j?.five_hour), w = s.parseWindow(j?.seven_day);
      if (x.status !== 200 || (!f && !w)) {
        s.error = "failed";
        if (x.status !== 0) console.warn("claude-usage: " + x.status + " " + String(x.responseText).slice(0, 200));
        return;
      }
      s.five = f;
      s.week = w;
      s.updatedAt = Date.now();
      s.error = "";
    };
    x.send();
  }
}
