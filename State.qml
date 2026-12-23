import QtQuick
import Quickshell
import Quickshell.Io

// Shared by the element and the panel: how much of the Claude Pro / Max limits is left.
// Reads Claude Code's login (~/.claude/.credentials.json) and asks the endpoint behind Claude
// Code's /usage. This file never refreshes the token itself: a refresh rotates the refresh token, and
// a write that races Claude Code's own would log it out. When the token has expired it runs
// `claude auth status --text` once, so Claude Code renews it with its own locks, and reads the file again.
// Power: nothing here runs on its own. refresh() is called when the element comes on screen
// (at most every 5 min), when the panel opens (at most every 60 s) and by the refresh button;
// claude only starts when the token has expired, at most every renewEvery ms.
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
  property double renewedAt: 0      // last time claude was started to renew the token
  readonly property int renewEvery: 10 * 60 * 1000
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
    blockAllReads: true   // blockLoading covers only the first load: text() right after reload() was the old file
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
    if (o.expiresAt && Date.now() >= o.expiresAt) { renew(o.accessToken, maxAge === undefined); return; }
    fetch(o.accessToken);
  }

  // Let Claude Code renew an expired login, then try again with whatever it wrote.
  // `old`: the token that was refused; nothing changed → "expired" (start Claude Code by hand).
  // `now`: the refresh button, which may try again before renewEvery has passed.
  function renew(old, now) {
    if (renewer.running) return;
    if (!now && Date.now() - renewedAt < renewEvery) { error = "expired"; return; }
    renewedAt = Date.now();
    busy = true;
    renewer.old = old;
    renewer.running = true;
    renewTimeout.restart();
  }

  property Process renewer: Process {
    property string old: ""
    // A login shell finds claude on NixOS (per-user profile) and ~/.local/bin (native installer).
    // --text, not --json: --json only reports the saved login and exits without renewing it.
    command: ["sh", "-lc", "PATH=\"$PATH:$HOME/.local/bin\"; exec claude auth status --text"]
    stdinEnabled: false
    onExited: (code) => {
      renewTimeout.stop();
      s.busy = false;
      s.creds.reload();
      let o = null;
      try { o = JSON.parse(s.creds.text())?.claudeAiOauth ?? null; } catch (e) {}
      const fresh = o?.accessToken && o.accessToken !== old && !(o.expiresAt && Date.now() >= o.expiresAt);
      if (!fresh) {
        if (code !== 0) console.warn("claude-usage: claude auth status exited with " + code);
        s.error = o?.accessToken ? "expired" : "login";
        return;
      }
      s.fetch(o.accessToken);
    }
  }
  // claude should answer in a few seconds; also covers sh never starting (no exited then).
  property Timer renewTimeout: Timer {
    interval: 30000
    onTriggered: {
      if (s.renewer.running) { s.renewer.signal(15); return; }
      s.busy = false;
      s.error = "expired";
    }
  }

  function fetch(token) {
    busy = true;
    const x = new XMLHttpRequest();
    x.open("GET", url);
    x.setRequestHeader("Authorization", "Bearer " + token);
    x.setRequestHeader("anthropic-beta", "oauth-2025-04-20");
    x.onreadystatechange = () => {
      if (x.readyState !== XMLHttpRequest.DONE) return;
      s.busy = false;
      if (x.status === 401) { s.renew(token); return; }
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

  // ---- For AI tools (tools/Get.qml) ----
  // The numbers the panel shows, read again only when older than a minute. Nothing runs by itself.
  property var aiWaiting: []
  onBusyChanged: if (!busy && aiWaiting.length) Qt.callLater(aiFlush)
  function aiFlush() {
    if (busy) return;   // the renewal went on to fetch
    const q = aiWaiting; aiWaiting = [];
    for (const f of q) f();
  }
  function aiRefresh(done) {
    if (hasData && Date.now() - updatedAt < 60000) { done(); return; }
    aiWaiting = aiWaiting.concat([done]);
    refresh();
    if (!busy) Qt.callLater(aiFlush);   // no credentials: refresh() ended at once
  }
  function aiProblem() {
    if (error === "login") return "Claude Code is not logged in on this computer (run claude and log in)";
    if (error === "expired") return "the Claude Code login could not be renewed: start Claude Code once";
    return "could not read the Claude usage (network or API error)";
  }
  function aiSummary() {
    const now = Date.now();
    const win = w => !w ? null : { left_percent: left(w, now), resets_at: w.resetsAt ? new Date(w.resetsAt).toISOString() : "",
                                   resets_in_min: w.resetsAt ? Math.max(0, Math.round((w.resetsAt - now) / 60000)) : undefined };
    const o = { plan, five_hour: win(five), weekly: win(week), updated_s_ago: updatedAt ? Math.round((now - updatedAt) / 1000) : undefined };
    if (error) o.problem = aiProblem();
    return o;
  }
}
