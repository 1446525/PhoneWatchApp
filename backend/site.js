export const SITE_HTML = String.raw`<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#071226">
<meta name="description" content="PhoneWatch live dashboard: battery, location, screen time and web activity from your other phone.">
<title>PhoneWatch — Live phone dashboard</title>
<link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 64 64'%3E%3Crect width='64' height='64' rx='16' fill='%23071226'/%3E%3Cpath d='M32 9l17 6v14c0 11-7 19-17 23-10-4-17-12-17-23V15z' fill='%232EE6A6'/%3E%3Cpath d='M32 15l11 4v10c0 8-5 14-11 17-6-3-11-9-11-17V19z' fill='%233B82F6'/%3E%3Crect x='26' y='22' width='12' height='19' rx='3' fill='%23071226'/%3E%3Cpath d='M24 32h4l2-5 3 9 2-4h5' fill='none' stroke='%232EE6A6' stroke-width='2.4' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E">
<style>
  :root {
    --bg: #071226;
    --bg-deep: #050d1c;
    --card: #0e1f3a;
    --card-2: #132a4b;
    --card-3: #183257;
    --line: rgba(170, 198, 255, 0.12);
    --line-strong: rgba(170, 198, 255, 0.2);
    --text: #f4f8ff;
    --muted: #93a7c8;
    --muted-2: #6f84a6;
    --mint: #2ee6a6;
    --mint-ink: #04271d;
    --blue: #3b82f6;
    --amber: #ffb547;
    --red: #ff5d6c;
    --radius: 26px;
    --mono: ui-monospace, "SF Mono", SFMono-Regular, Menlo, Consolas, monospace;
  }
  * { box-sizing: border-box; }
  html { scroll-behavior: smooth; }
  body {
    margin: 0;
    min-height: 100vh;
    background: var(--bg);
    color: var(--text);
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
    -webkit-font-smoothing: antialiased;
    text-rendering: optimizeLegibility;
    overflow-x: hidden;
  }
  body::before {
    content: "";
    position: fixed;
    inset: 0;
    pointer-events: none;
    background-image: linear-gradient(rgba(120, 160, 230, 0.045) 1px, transparent 1px), linear-gradient(90deg, rgba(120, 160, 230, 0.045) 1px, transparent 1px);
    background-size: 48px 48px;
    -webkit-mask-image: radial-gradient(ellipse 85% 60% at 50% 0%, #000 30%, transparent 100%);
    mask-image: radial-gradient(ellipse 85% 60% at 50% 0%, #000 30%, transparent 100%);
    z-index: 0;
  }
  button, input { font: inherit; }
  button { cursor: pointer; }
  a { color: inherit; }
  [hidden] { display: none !important; }
  .topbar {
    position: relative;
    z-index: 2;
    max-width: 1224px;
    margin: 0 auto;
    padding: 22px 24px;
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 16px;
  }
  .brand {
    display: inline-flex;
    align-items: center;
    gap: 11px;
    text-decoration: none;
    font-weight: 750;
    font-size: 19px;
    letter-spacing: -0.02em;
  }
  .brand svg { display: block; }
  .top-actions { display: flex; align-items: center; gap: 10px; flex-wrap: wrap; justify-content: flex-end; }
  .code-chip {
    font-family: var(--mono);
    font-size: 13px;
    letter-spacing: 0.08em;
    color: var(--mint);
    background: rgba(46, 230, 166, 0.1);
    border: 1px solid rgba(46, 230, 166, 0.25);
    border-radius: 999px;
    padding: 8px 13px;
    white-space: nowrap;
  }
  .btn {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    gap: 8px;
    min-height: 46px;
    padding: 0 18px;
    border-radius: 14px;
    border: 1px solid transparent;
    font-weight: 650;
    font-size: 15px;
    letter-spacing: -0.01em;
    text-decoration: none;
    transition: transform 0.16s ease, background 0.16s ease, border-color 0.16s ease, opacity 0.16s ease;
    -webkit-tap-highlight-color: transparent;
  }
  .btn:active { transform: scale(0.98); }
  .btn:focus-visible, input:focus-visible, a:focus-visible { outline: 2px solid var(--mint); outline-offset: 3px; }
  .btn-primary { background: var(--mint); color: var(--mint-ink); box-shadow: 0 10px 26px rgba(46, 230, 166, 0.18); }
  .btn-primary:hover { background: #4af0b6; }
  .btn-primary:disabled { opacity: 0.55; cursor: progress; }
  .btn-ghost { background: var(--card); color: var(--text); border-color: var(--line); }
  .btn-ghost:hover { background: var(--card-2); border-color: var(--line-strong); }
  .btn-small { min-height: 40px; padding: 0 14px; border-radius: 12px; font-size: 14px; }
  .icon { width: 18px; height: 18px; flex: none; }
  main { position: relative; z-index: 1; }

  /* Landing */
  .landing {
    max-width: 1224px;
    margin: 0 auto;
    padding: 42px 24px 72px;
    display: grid;
    grid-template-columns: minmax(0, 1.08fr) minmax(0, 0.92fr);
    gap: 56px;
    align-items: center;
    min-height: calc(100vh - 190px);
  }
  .eyebrow {
    display: inline-flex;
    align-items: center;
    gap: 8px;
    font-size: 12px;
    font-weight: 700;
    letter-spacing: 0.14em;
    text-transform: uppercase;
    color: var(--muted);
  }
  .eyebrow .dot { width: 8px; height: 8px; border-radius: 50%; background: var(--mint); box-shadow: 0 0 0 4px rgba(46, 230, 166, 0.12); }
  .landing h1 {
    margin: 20px 0 20px;
    font-size: clamp(2.6rem, 6.2vw, 5rem);
    line-height: 0.99;
    letter-spacing: -0.05em;
    font-weight: 780;
  }
  .landing h1 span { color: var(--mint); }
  .landing-copy > p {
    margin: 0;
    max-width: 560px;
    color: var(--muted);
    font-size: clamp(1.02rem, 1.6vw, 1.18rem);
    line-height: 1.58;
  }
  .pair-form { margin-top: 34px; max-width: 600px; }
  .pair-form label, .field-label {
    display: block;
    color: var(--muted);
    font-size: 12px;
    font-weight: 700;
    letter-spacing: 0.12em;
    text-transform: uppercase;
    margin-bottom: 10px;
  }
  .code-row { display: flex; gap: 10px; align-items: stretch; }
  .code-row input {
    flex: 1;
    min-width: 0;
    height: 58px;
    background: var(--card);
    border: 1px solid var(--line-strong);
    border-radius: 16px;
    padding: 0 18px;
    color: var(--text);
    font-family: var(--mono);
    font-size: clamp(1.15rem, 3vw, 1.45rem);
    font-weight: 650;
    letter-spacing: 0.16em;
    text-transform: uppercase;
    transition: border-color 0.16s ease, box-shadow 0.16s ease;
  }
  .code-row input::placeholder { color: var(--muted-2); opacity: 0.65; }
  .code-row input:focus { outline: none; border-color: var(--mint); box-shadow: 0 0 0 4px rgba(46, 230, 166, 0.12); }
  .code-row .btn { min-height: 58px; padding: 0 24px; border-radius: 16px; white-space: nowrap; }
  .help { margin: 12px 0 0; color: var(--muted-2); font-size: 14px; line-height: 1.5; }
  .form-error { margin: 14px 0 0; color: #ffd5da; background: rgba(255, 93, 108, 0.12); border: 1px solid rgba(255, 93, 108, 0.3); padding: 11px 14px; border-radius: 12px; font-size: 14px; line-height: 1.45; }
  .feature-list {
    list-style: none;
    display: flex;
    flex-wrap: wrap;
    gap: 10px;
    padding: 0;
    margin: 30px 0 0;
  }
  .feature-list li {
    display: inline-flex;
    align-items: center;
    gap: 8px;
    padding: 9px 13px;
    border-radius: 999px;
    border: 1px solid var(--line);
    background: rgba(14, 31, 58, 0.65);
    color: #c5d4ec;
    font-size: 13.5px;
    font-weight: 550;
  }
  .feature-list li::before { content: ""; width: 6px; height: 6px; border-radius: 50%; background: var(--blue); }
  .preview { position: relative; display: flex; justify-content: center; padding: 26px 10px; }
  .phone-mock {
    width: min(360px, 100%);
    background: var(--card);
    border: 1px solid var(--line-strong);
    border-radius: 38px;
    padding: 22px;
    box-shadow: 0 34px 90px rgba(0, 0, 0, 0.45);
  }
  .mock-top { display: flex; justify-content: space-between; align-items: center; margin-bottom: 20px; }
  .mock-pill { width: 66px; height: 8px; border-radius: 99px; background: var(--card-3); }
  .mock-live { display: inline-flex; align-items: center; gap: 6px; font-size: 10px; font-weight: 750; letter-spacing: 0.12em; color: var(--mint); }
  .mock-live::before { content: ""; width: 6px; height: 6px; border-radius: 50%; background: var(--mint); }
  .mock-device { font-size: 21px; font-weight: 750; letter-spacing: -0.03em; margin-bottom: 2px; }
  .mock-sub { color: var(--muted); font-size: 12.5px; margin-bottom: 18px; }
  .mock-battery { display: flex; align-items: center; gap: 16px; background: var(--card-2); border-radius: 22px; padding: 16px; margin-bottom: 12px; }
  .mock-battery svg { flex: none; }
  .mock-pct { font-size: 34px; font-weight: 780; letter-spacing: -0.04em; font-variant-numeric: tabular-nums; }
  .mock-state { color: var(--muted); font-size: 12.5px; margin-top: 2px; }
  .mock-stat { background: var(--card-2); border-radius: 20px; padding: 15px 16px 14px; margin-bottom: 12px; }
  .mock-stat-head { display: flex; justify-content: space-between; align-items: baseline; color: var(--muted); font-size: 12px; margin-bottom: 8px; }
  .mock-stat-head strong { color: var(--text); font-size: 23px; font-weight: 750; letter-spacing: -0.03em; }
  .mock-bars { display: flex; align-items: flex-end; gap: 7px; height: 52px; }
  .mock-bars i { flex: 1; border-radius: 5px 5px 3px 3px; background: rgba(59, 130, 246, 0.35); }
  .mock-bars i.today { background: var(--mint); }
  .mock-visits { background: var(--card-2); border-radius: 20px; padding: 6px 14px; }
  .mock-visit { display: flex; align-items: center; gap: 10px; padding: 10px 0; border-bottom: 1px solid var(--line); }
  .mock-visit:last-child { border-bottom: 0; }
  .mock-mark { width: 30px; height: 30px; border-radius: 9px; display: grid; place-items: center; font-weight: 800; font-size: 13px; background: rgba(59, 130, 246, 0.22); color: #9ec2ff; flex: none; }
  .mock-visit strong { display: block; font-size: 12.5px; font-weight: 650; }
  .mock-visit small { display: block; color: var(--muted); font-size: 11px; margin-top: 1px; }
  .mock-chip {
    position: absolute;
    display: inline-flex;
    align-items: center;
    gap: 8px;
    background: var(--card-3);
    border: 1px solid var(--line-strong);
    border-radius: 999px;
    padding: 10px 14px;
    font-size: 12.5px;
    font-weight: 650;
    color: #dbe7fb;
    box-shadow: 0 16px 38px rgba(0, 0, 0, 0.35);
  }
  .mock-chip span { width: 8px; height: 8px; border-radius: 50%; background: var(--mint); }
  .chip-a { top: 40px; left: -6px; }
  .chip-b { bottom: 54px; right: -10px; }

  /* Dashboard */
  .dashboard { max-width: 1224px; margin: 0 auto; padding: 14px 24px 40px; }
  .device-head { display: flex; align-items: flex-end; justify-content: space-between; gap: 20px; margin-bottom: 22px; }
  .device-head h1 { margin: 12px 0 6px; font-size: clamp(2rem, 4vw, 3rem); line-height: 1.02; letter-spacing: -0.045em; font-weight: 780; }
  .device-head p { margin: 0; color: var(--muted); font-size: 15px; line-height: 1.45; }
  .status-pill {
    display: inline-flex;
    align-items: center;
    gap: 8px;
    font-size: 12px;
    font-weight: 750;
    letter-spacing: 0.12em;
    text-transform: uppercase;
    padding: 8px 12px;
    border-radius: 999px;
    border: 1px solid var(--line);
    background: var(--card);
    color: var(--muted);
  }
  .status-pill::before { content: ""; width: 8px; height: 8px; border-radius: 50%; background: var(--muted); }
  .status-pill.live { color: var(--mint); border-color: rgba(46, 230, 166, 0.25); background: rgba(46, 230, 166, 0.08); }
  .status-pill.live::before { background: var(--mint); box-shadow: 0 0 0 4px rgba(46, 230, 166, 0.14); animation: pulse 2.4s ease-in-out infinite; }
  .status-pill.recent { color: var(--amber); border-color: rgba(255, 181, 71, 0.25); background: rgba(255, 181, 71, 0.08); }
  .status-pill.recent::before { background: var(--amber); }
  .status-pill.offline { color: #ffb3bc; border-color: rgba(255, 93, 108, 0.25); background: rgba(255, 93, 108, 0.08); }
  .status-pill.offline::before { background: var(--red); }
  @keyframes pulse { 0%, 100% { box-shadow: 0 0 0 3px rgba(46, 230, 166, 0.12); } 50% { box-shadow: 0 0 0 6px rgba(46, 230, 166, 0.04); } }
  .error-banner { margin: 0 0 16px; padding: 12px 15px; border-radius: 14px; background: rgba(255, 181, 71, 0.1); border: 1px solid rgba(255, 181, 71, 0.25); color: #ffddb0; font-size: 14px; line-height: 1.45; }
  .dash-grid { display: grid; grid-template-columns: repeat(12, minmax(0, 1fr)); gap: 18px; align-items: stretch; }
  .card {
    background: var(--card);
    border: 1px solid var(--line);
    border-radius: var(--radius);
    padding: 24px;
    min-width: 0;
    box-shadow: 0 18px 48px rgba(0, 0, 0, 0.16);
  }
  .span-4 { grid-column: span 4; }
  .span-5 { grid-column: span 5; }
  .span-7 { grid-column: span 7; }
  .span-8 { grid-column: span 8; }
  .span-12 { grid-column: span 12; }
  .card-head { display: flex; align-items: flex-start; justify-content: space-between; gap: 12px; margin-bottom: 18px; }
  .card-kicker { color: var(--muted); font-size: 11.5px; font-weight: 700; letter-spacing: 0.12em; text-transform: uppercase; margin: 0 0 5px; }
  .card-title { margin: 0; font-size: 18px; font-weight: 720; letter-spacing: -0.02em; }
  .card-note { margin: 14px 0 0; color: var(--muted-2); font-size: 12.5px; line-height: 1.45; }
  .chip { display: inline-flex; align-items: center; gap: 6px; padding: 6px 10px; border-radius: 999px; font-size: 12px; font-weight: 650; background: var(--card-2); color: var(--muted); border: 1px solid var(--line); white-space: nowrap; }
  .chip.good { color: var(--mint); border-color: rgba(46, 230, 166, 0.22); background: rgba(46, 230, 166, 0.08); }
  .chip.warn { color: var(--amber); border-color: rgba(255, 181, 71, 0.24); background: rgba(255, 181, 71, 0.08); }
  .chip.bad { color: #ffb3bc; border-color: rgba(255, 93, 108, 0.24); background: rgba(255, 93, 108, 0.08); }
  .empty-state { display: flex; flex-direction: column; align-items: center; justify-content: center; text-align: center; gap: 8px; min-height: 170px; color: var(--muted); font-size: 14px; line-height: 1.5; padding: 18px; }
  .empty-state strong { color: var(--text); font-size: 16px; font-weight: 700; }
  .empty-icon { width: 46px; height: 46px; border-radius: 15px; background: var(--card-2); display: grid; place-items: center; color: var(--muted); margin-bottom: 4px; }

  /* Battery */
  .battery-layout { display: flex; flex-direction: column; align-items: center; gap: 16px; }
  .ring-wrap { position: relative; width: 190px; height: 190px; }
  .ring-wrap svg { width: 100%; height: 100%; transform: rotate(-90deg); }
  .ring-track { fill: none; stroke: rgba(255, 255, 255, 0.07); stroke-width: 14; }
  .ring-value { fill: none; stroke: var(--mint); stroke-width: 14; stroke-linecap: round; transition: stroke-dashoffset 0.7s cubic-bezier(0.22, 1, 0.36, 1); }
  .ring-value.warn { stroke: var(--amber); }
  .ring-value.bad { stroke: var(--red); }
  .ring-center { position: absolute; inset: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; text-align: center; }
  .battery-number { font-size: 46px; font-weight: 790; letter-spacing: -0.055em; line-height: 1; font-variant-numeric: tabular-nums; }
  .battery-state { margin-top: 6px; color: var(--muted); font-size: 13px; font-weight: 600; }
  .battery-chips { display: flex; flex-wrap: wrap; justify-content: center; gap: 8px; }

  /* Screen time */
  .screen-top { display: flex; align-items: flex-end; justify-content: space-between; gap: 18px; margin-bottom: 18px; }
  .screen-total { font-size: clamp(2.4rem, 4.2vw, 3.5rem); font-weight: 790; letter-spacing: -0.055em; line-height: 1; font-variant-numeric: tabular-nums; }
  .screen-sub { margin-top: 8px; color: var(--muted); font-size: 13.5px; line-height: 1.4; }
  .bars { display: flex; align-items: flex-end; gap: 10px; height: 128px; padding-top: 8px; }
  .bar-col { flex: 1; min-width: 0; display: flex; flex-direction: column; align-items: center; justify-content: flex-end; gap: 8px; height: 100%; }
  .bar-track { width: 100%; max-width: 34px; height: 100%; display: flex; align-items: flex-end; justify-content: center; }
  .bar-fill { width: 100%; border-radius: 8px 8px 4px 4px; background: rgba(59, 130, 246, 0.4); min-height: 5px; transition: height 0.6s cubic-bezier(0.22, 1, 0.36, 1); }
  .bar-col.today .bar-fill { background: var(--mint); }
  .bar-label { font-size: 11.5px; font-weight: 650; color: var(--muted-2); }
  .bar-col.today .bar-label { color: var(--mint); }

  /* Location */
  .map-wrap { position: relative; height: 220px; border-radius: 18px; overflow: hidden; background: var(--card-2); border: 1px solid var(--line); }
  .map-wrap iframe { width: 100%; height: 100%; border: 0; display: block; filter: invert(0.9) hue-rotate(185deg) saturate(0.72) brightness(0.88) contrast(1.05); }
  .map-placeholder { position: absolute; inset: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; text-align: center; gap: 8px; color: var(--muted); font-size: 13.5px; padding: 20px; }
  .map-place-drift { position: absolute; left: 12px; bottom: 12px; right: 12px; display: flex; align-items: center; gap: 8px; background: rgba(7, 18, 38, 0.86); backdrop-filter: blur(10px); -webkit-backdrop-filter: blur(10px); border: 1px solid var(--line); border-radius: 13px; padding: 10px 12px; font-size: 12.5px; color: #d9e6fb; }
  .map-place-drift span { width: 8px; height: 8px; border-radius: 50%; background: var(--mint); flex: none; }
  .location-body { margin-top: 16px; }
  .location-name { margin: 0; font-size: 20px; font-weight: 730; letter-spacing: -0.025em; line-height: 1.25; overflow-wrap: anywhere; }
  .location-coords { margin: 6px 0 0; color: var(--muted); font-family: var(--mono); font-size: 12.5px; letter-spacing: 0.01em; }
  .location-actions { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 10px; margin-top: 16px; }
  .location-updated { color: var(--muted-2); font-size: 12.5px; }

  /* Web activity */
  .visit-list { display: flex; flex-direction: column; }
  .day-heading { padding: 14px 0 6px; color: var(--muted); font-size: 11.5px; font-weight: 750; letter-spacing: 0.12em; text-transform: uppercase; }
  .day-heading:first-child { padding-top: 0; }
  .visit { display: flex; align-items: center; gap: 12px; padding: 11px 8px; margin: 0 -8px; border-radius: 14px; text-decoration: none; transition: background 0.15s ease; min-width: 0; }
  a.visit:hover { background: var(--card-2); }
  .site-mark { width: 40px; height: 40px; border-radius: 12px; display: grid; place-items: center; font-weight: 780; font-size: 16px; flex: none; }
  .visit-main { min-width: 0; flex: 1; }
  .visit-title { display: block; font-size: 14.5px; font-weight: 650; color: #e8f0fe; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .visit-domain { display: block; margin-top: 2px; font-size: 12.5px; color: var(--muted); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .visit-time { flex: none; color: var(--muted-2); font-size: 12px; font-variant-numeric: tabular-nums; white-space: nowrap; }
  .web-count { color: var(--muted); font-size: 13px; font-weight: 600; white-space: nowrap; }

  /* Device details */
  .detail-list { display: grid; gap: 0; }
  .detail-row { display: flex; align-items: center; justify-content: space-between; gap: 16px; padding: 13px 0; border-bottom: 1px solid var(--line); }
  .detail-row:last-child { border-bottom: 0; padding-bottom: 0; }
  .detail-label { color: var(--muted); font-size: 13.5px; flex: none; }
  .detail-value { font-size: 14px; font-weight: 620; text-align: right; overflow-wrap: anywhere; }
  .storage-wrap { width: 100%; max-width: 190px; }
  .storage-numbers { display: flex; justify-content: space-between; font-size: 12px; color: var(--muted); margin-bottom: 6px; gap: 8px; }
  .storage-numbers strong { color: var(--text); font-weight: 650; }
  .meter { height: 7px; border-radius: 99px; background: var(--card-3); overflow: hidden; }
  .meter i { display: block; height: 100%; border-radius: inherit; background: var(--blue); }
  .meter i.high { background: var(--amber); }
  .meter i.critical { background: var(--red); }

  /* Battery rhythm */
  .rhythm-wrap { background: var(--card-2); border: 1px solid var(--line); border-radius: 18px; padding: 14px 12px 8px; }
  .rhythm-wrap svg { display: block; width: 100%; height: auto; overflow: visible; }
  .rhythm-grid { stroke: rgba(255, 255, 255, 0.08); stroke-width: 1; stroke-dasharray: 3 5; }
  .rhythm-line { fill: none; stroke: var(--mint); stroke-width: 2.6; stroke-linecap: round; stroke-linejoin: round; }
  .rhythm-dot { fill: var(--card); stroke: var(--mint); stroke-width: 2.2; }
  .rhythm-labels { display: flex; justify-content: space-between; color: var(--muted-2); font-size: 11.5px; padding: 2px 4px 4px; }
  .rhythm-stats { display: flex; gap: 8px; flex-wrap: wrap; margin-top: 14px; }

  .waiting-card { display: flex; flex-direction: column; align-items: center; text-align: center; gap: 10px; padding: 54px 24px; }
  .waiting-card h2 { margin: 4px 0 0; font-size: 24px; letter-spacing: -0.03em; }
  .waiting-card p { margin: 0; max-width: 480px; color: var(--muted); font-size: 15px; line-height: 1.55; }
  .waiting-card .btn { margin-top: 10px; }
  .loading-inline { display: inline-block; width: 16px; height: 16px; border-radius: 50%; border: 2px solid rgba(4, 39, 29, 0.25); border-top-color: var(--mint-ink); animation: spin 0.8s linear infinite; }
  .btn-ghost .loading-inline { border-color: rgba(255, 255, 255, 0.22); border-top-color: var(--text); }
  @keyframes spin { to { transform: rotate(360deg); } }
  .footer { max-width: 1224px; margin: 0 auto; padding: 12px 24px 36px; color: var(--muted-2); font-size: 12.5px; text-align: center; line-height: 1.5; position: relative; z-index: 1; }
  .spin { animation: spin 0.8s linear infinite; }

  @media (max-width: 1080px) {
    .chip-a { left: -2px; }
    .chip-b { right: 0; }
    .span-4 { grid-column: span 5; }
    .span-8 { grid-column: span 7; }
  }
  @media (max-width: 960px) {
    .landing { grid-template-columns: 1fr; gap: 26px; padding-top: 28px; min-height: 0; }
    .preview { padding: 8px 0 14px; }
    .phone-mock { width: min(340px, 100%); }
    .chip-a { left: 4px; top: 18px; }
    .chip-b { right: 4px; bottom: 30px; }
    .span-4, .span-5, .span-7, .span-8 { grid-column: span 12; }
    .battery-layout { flex-direction: row; justify-content: center; gap: 26px; }
  }
  @media (max-width: 640px) {
    .topbar { padding: 16px 16px 8px; }
    .landing { padding: 22px 16px 52px; }
    .landing h1 { margin-top: 16px; }
    .code-row { flex-direction: column; }
    .code-row .btn { min-height: 52px; }
    .code-row input { height: 56px; text-align: center; }
    .preview { display: none; }
    .dashboard { padding: 10px 16px 28px; }
    .device-head { align-items: flex-start; flex-direction: column; gap: 12px; margin-bottom: 16px; }
    .head-actions { width: 100%; }
    .head-actions .btn { width: 100%; }
    .card { padding: 20px; border-radius: 22px; }
    .dash-grid { gap: 14px; }
    .battery-layout { flex-direction: column; }
    .screen-top { flex-direction: column; align-items: flex-start; gap: 10px; }
    .bars { gap: 7px; height: 112px; }
    .top-actions { gap: 6px; }
    .top-actions .btn span { display: none; }
    .top-actions .btn { padding: 0 12px; }
    .top-actions .btn .icon { margin: 0; }
    .code-chip { font-size: 12px; padding: 7px 10px; }
    .visit { padding: 10px 4px; margin: 0 -4px; }
    .visit-time { display: none; }
  }
  @media (prefers-reduced-motion: reduce) {
    html { scroll-behavior: auto; }
    *, *::before, *::after { animation-duration: 0.01ms !important; animation-iteration-count: 1 !important; transition-duration: 0.01ms !important; }
  }
</style>
</head>
<body>
<header class="topbar">
  <a class="brand" href="/" aria-label="PhoneWatch home">
    <svg width="38" height="38" viewBox="0 0 64 64" aria-hidden="true">
      <path d="M32 7l19 7v15c0 12-8 21-19 26-11-5-19-14-19-26V14z" fill="#2EE6A6"/>
      <path d="M32 14l12 4.5V29c0 8-5 14-12 18-7-4-12-10-12-18V18.5z" fill="#3B82F6"/>
      <rect x="25.5" y="21" width="13" height="21" rx="3.5" fill="#071226"/>
      <path d="M23 32h4.4l2.1-5.4 3.2 10 2.2-4.6H40" fill="none" stroke="#2EE6A6" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/>
    </svg>
    <span>PhoneWatch</span>
  </a>
  <div class="top-actions" id="topActions" hidden>
    <span class="code-chip" id="codeChip"></span>
    <button class="btn btn-ghost btn-small" id="refreshBtn" type="button" aria-label="Refresh dashboard">
      <svg class="icon" id="refreshIcon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 11a8 8 0 0 0-14.9-3.9L4 9"/><path d="M4 4v5h5"/><path d="M4 13a8 8 0 0 0 14.9 3.9L20 15"/><path d="M20 20v-5h-5"/></svg>
      <span>Refresh</span>
    </button>
    <button class="btn btn-ghost btn-small" id="changeBtn" type="button">Change code</button>
  </div>
</header>

<main>
  <section id="landing" class="landing" aria-labelledby="landingTitle">
    <div class="landing-copy">
      <div class="eyebrow"><span class="dot"></span> Private phone link</div>
      <h1 id="landingTitle">Your other phone's pulse,<br><span>on any screen.</span></h1>
      <p>See battery, location, screen time and the websites visited, synced from PhoneWatch on your other phone.</p>
      <form id="pairForm" class="pair-form" novalidate>
        <label for="codeInput">Pairing code</label>
        <div class="code-row">
          <input id="codeInput" name="code" type="text" inputmode="text" placeholder="ABCD-2345" maxlength="9" autocomplete="off" autocapitalize="characters" spellcheck="false" aria-describedby="codeHelp">
          <button class="btn btn-primary" id="connectBtn" type="submit">View dashboard</button>
        </div>
        <p class="help" id="codeHelp">Open PhoneWatch on the monitored phone and tap Monitor this phone to find its 8-character code.</p>
        <p class="form-error" id="pairError" role="alert" hidden></p>
      </form>
      <ul class="feature-list" aria-label="What you can see">
        <li>Battery &amp; charging</li>
        <li>Live location</li>
        <li>Screen time</li>
        <li>Websites visited</li>
      </ul>
    </div>
    <div class="preview" aria-hidden="true">
      <div class="phone-mock">
        <div class="mock-top"><span class="mock-pill"></span><span class="mock-live">LIVE</span></div>
        <div class="mock-device">My iPhone</div>
        <div class="mock-sub">iPhone 16 Pro · Synced just now</div>
        <div class="mock-battery">
          <svg width="94" height="94" viewBox="0 0 120 120">
            <circle cx="60" cy="60" r="48" fill="none" stroke="rgba(255,255,255,0.07)" stroke-width="10"/>
            <circle cx="60" cy="60" r="48" fill="none" stroke="#2EE6A6" stroke-width="10" stroke-linecap="round" stroke-dasharray="301.6" stroke-dashoffset="66" transform="rotate(-90 60 60)"/>
            <text x="60" y="66" text-anchor="middle" font-size="24" font-weight="750" fill="#F4F8FF" font-family="-apple-system, sans-serif">78%</text>
          </svg>
          <div>
            <div class="mock-pct">Battery</div>
            <div class="mock-state">On battery · Good</div>
          </div>
        </div>
        <div class="mock-stat">
          <div class="mock-stat-head"><span>Screen time today</span><strong>2h 14m</strong></div>
          <div class="mock-bars">
            <i style="height:44%"></i><i style="height:62%"></i><i style="height:50%"></i><i style="height:84%"></i><i style="height:100%"></i><i style="height:34%"></i><i class="today" style="height:70%"></i>
          </div>
        </div>
        <div class="mock-visits">
          <div class="mock-visit"><span class="mock-mark">G</span><div><strong>github.com</strong><small>5m ago</small></div></div>
          <div class="mock-visit"><span class="mock-mark">W</span><div><strong>wikipedia.org</strong><small>22m ago</small></div></div>
          <div class="mock-visit"><span class="mock-mark">A</span><div><strong>apple.com</strong><small>1h ago</small></div></div>
        </div>
      </div>
      <div class="mock-chip chip-a"><span></span> Location shared</div>
      <div class="mock-chip chip-b"><span></span> Battery 78%</div>
    </div>
  </section>

  <section id="dashboard" class="dashboard" hidden aria-live="polite">
    <div class="device-head">
      <div>
        <div class="status-pill" id="statusPill">Connecting</div>
        <h1 id="deviceName">PhoneWatch</h1>
        <p id="deviceSub">Loading the latest snapshot…</p>
      </div>
      <div class="head-actions">
        <button class="btn btn-primary" id="refreshBtnMain" type="button">
          <svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 11a8 8 0 0 0-14.9-3.9L4 9"/><path d="M4 4v5h5"/><path d="M4 13a8 8 0 0 0 14.9 3.9L20 15"/><path d="M20 20v-5h-5"/></svg>
          <span>Refresh now</span>
        </button>
      </div>
    </div>

    <div class="error-banner" id="errorBanner" hidden role="alert"></div>

    <div class="card waiting-card" id="waitingCard" hidden>
      <div class="empty-icon">
        <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="6" y="2.5" width="12" height="19" rx="3"/><path d="M10 18.5h4"/><path d="M12 7v6"/><path d="M9.5 9.5 12 7l2.5 2.5"/></svg>
      </div>
      <h2>Paired and ready</h2>
      <p id="waitingText">Waiting for the first sync. Open PhoneWatch on the monitored phone and keep it nearby.</p>
      <button class="btn btn-primary" id="waitingRetry" type="button">Check again</button>
    </div>

    <div class="dash-grid" id="dashGrid" hidden>
      <article class="card span-4" aria-labelledby="batteryTitle">
        <div class="card-head">
          <div><p class="card-kicker">Power</p><h2 class="card-title" id="batteryTitle">Battery</h2></div>
          <span class="chip" id="batteryChip">—</span>
        </div>
        <div class="battery-layout">
          <div class="ring-wrap">
            <svg viewBox="0 0 190 190" aria-hidden="true">
              <circle class="ring-track" cx="95" cy="95" r="76"></circle>
              <circle class="ring-value" id="batteryRing" cx="95" cy="95" r="76" stroke-dasharray="477.52" stroke-dashoffset="477.52"></circle>
            </svg>
            <div class="ring-center">
              <div class="battery-number" id="batteryNumber">—</div>
              <div class="battery-state" id="batteryState">Waiting</div>
            </div>
          </div>
          <div class="battery-chips" id="batteryChips"></div>
        </div>
        <p class="card-note">Battery level reported by the monitored phone at its last sync.</p>
      </article>

      <article class="card span-8" aria-labelledby="screenTitle">
        <div class="card-head">
          <div><p class="card-kicker">Activity</p><h2 class="card-title" id="screenTitle">Screen time</h2></div>
          <span class="chip" id="weekChip">This week</span>
        </div>
        <div class="screen-top">
          <div>
            <div class="screen-total" id="screenToday">0m</div>
            <div class="screen-sub">tracked today on PhoneWatch</div>
          </div>
        </div>
        <div class="bars" id="screenBars" role="img" aria-label="Screen time over the last seven days"></div>
        <p class="card-note">PhoneWatch counts time spent in its app and browser, since iOS keeps other apps' usage private.</p>
      </article>

      <article class="card span-5" aria-labelledby="locationTitle">
        <div class="card-head">
          <div><p class="card-kicker">Whereabouts</p><h2 class="card-title" id="locationTitle">Location</h2></div>
          <span class="chip" id="locationChip">—</span>
        </div>
        <div class="map-wrap">
          <div class="map-placeholder" id="mapPlaceholder">
            <div class="empty-icon">
              <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 10c0 5.2-8 12-8 12S4 15.2 4 10a8 8 0 1 1 16 0Z"/><circle cx="12" cy="10" r="2.6"/></svg>
            </div>
            <span>Location has not been shared yet.</span>
          </div>
          <iframe id="mapFrame" title="Map showing the phone's location" loading="lazy" referrerpolicy="no-referrer" hidden></iframe>
          <div class="map-place-drift" id="mapDrift" hidden><span></span><span id="mapDriftText">Updated just now</span></div>
        </div>
        <div class="location-body">
          <h3 class="location-name" id="locationName">No location yet</h3>
          <p class="location-coords" id="locationCoords">Open PhoneWatch on the other phone and allow location access.</p>
          <div class="location-actions">
            <span class="location-updated" id="locationUpdated"></span>
            <a class="btn btn-ghost btn-small" id="mapsLink" href="#" target="_blank" rel="noopener noreferrer" hidden>Open in Maps</a>
          </div>
        </div>
      </article>

      <article class="card span-7" aria-labelledby="webTitle">
        <div class="card-head">
          <div><p class="card-kicker">Browsing</p><h2 class="card-title" id="webTitle">Websites visited</h2></div>
          <span class="web-count" id="webCount"></span>
        </div>
        <div class="visit-list" id="visitList"></div>
        <div class="empty-state" id="webEmpty" hidden>
          <div class="empty-icon">
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M3 12h18"/><path d="M12 3c2.5 2.6 3.8 5.7 3.8 9s-1.3 6.4-3.8 9c-2.5-2.6-3.8-5.7-3.8-9S9.5 5.6 12 3Z"/></svg>
          </div>
          <strong>No websites yet</strong>
          <span>Pages opened in PhoneWatch's browser on the monitored phone will show up here.</span>
        </div>
        <p class="card-note">Captured by PhoneWatch's built-in browser. Apple does not let apps read Safari history.</p>
      </article>

      <article class="card span-5" aria-labelledby="rhythmTitle">
        <div class="card-head">
          <div><p class="card-kicker">History</p><h2 class="card-title" id="rhythmTitle">Battery rhythm</h2></div>
          <span class="chip" id="rhythmChip">—</span>
        </div>
        <div id="rhythmContent"></div>
        <p class="card-note">Recent battery samples, spaced out automatically to save power.</p>
      </article>

      <article class="card span-7" aria-labelledby="deviceTitle">
        <div class="card-head">
          <div><p class="card-kicker">Hardware</p><h2 class="card-title" id="deviceTitle">Device details</h2></div>
          <span class="chip" id="deviceChip">—</span>
        </div>
        <div class="detail-list" id="detailList"></div>
      </article>

      <article class="card span-5" aria-labelledby="networkTitle">
        <div class="card-head">
          <div><p class="card-kicker">Connection</p><h2 class="card-title" id="networkTitle">Network &amp; status</h2></div>
          <span class="chip" id="networkChip">—</span>
        </div>
        <div class="detail-list" id="statusList"></div>
        <p class="card-note">Last successful sync: <span id="lastSyncInline">—</span></p>
      </article>
    </div>
  </section>
</main>

<footer class="footer">PhoneWatch · Your data travels over HTTPS and is only visible to someone with the pairing code.</footer>

<script>
(function () {
  'use strict';

  var REFRESH_MS = 20000;
  var RING_CIRCUMFERENCE = 2 * Math.PI * 76;
  var state = { code: '', payload: null, timer: null, loading: false, refreshing: false, renderPending: false };

  function $(id) { return document.getElementById(id); }
  function show(el, visible) { if (el) el.hidden = !visible; }
  function setText(id, text) { var el = $(id); if (el) el.textContent = text; }

  function normalizeCode(value) {
    return String(value || '').toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 8);
  }
  function formatCode(raw) {
    var code = normalizeCode(raw);
    return code.length > 4 ? code.slice(0, 4) + '-' + code.slice(4) : code;
  }
  function formatDuration(seconds) {
    var s = Math.max(0, Math.round(Number(seconds) || 0));
    if (s < 60) return s > 0 ? '<1m' : '0m';
    var totalMinutes = Math.round(s / 60);
    var h = Math.floor(totalMinutes / 60);
    var m = totalMinutes % 60;
    if (h > 0) return h + 'h ' + m + 'm';
    return m + 'm';
  }
  function formatBytes(bytes) {
    var n = Number(bytes);
    if (!isFinite(n) || n <= 0) return '—';
    var gb = n / 1000000000;
    if (gb >= 100) return Math.round(gb) + ' GB';
    return (Math.round(gb * 10) / 10) + ' GB';
  }
  function parseDate(value) {
    if (!value) return null;
    var d = new Date(value);
    return isNaN(d.getTime()) ? null : d;
  }
  function timeAgo(value) {
    var d = parseDate(value);
    if (!d) return 'Unknown';
    var s = Math.floor((Date.now() - d.getTime()) / 1000);
    if (s < 0) s = 0;
    if (s < 10) return 'just now';
    if (s < 60) return s + 's ago';
    var m = Math.floor(s / 60);
    if (m < 60) return m + 'm ago';
    var h = Math.floor(m / 60);
    if (h < 24) return h + 'h ago';
    var days = Math.floor(h / 24);
    return days === 1 ? '1 day ago' : days + ' days ago';
  }
  function clockTime(value) {
    var d = parseDate(value);
    if (!d) return '—';
    return d.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
  }
  function dayKey(d) {
    return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');
  }
  function dayHeading(d) {
    var now = new Date();
    if (dayKey(d) === dayKey(now)) return 'Today';
    var y = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
    if (dayKey(d) === dayKey(y)) return 'Yesterday';
    return d.toLocaleDateString([], { weekday: 'short', month: 'short', day: 'numeric' });
  }
  function el(tag, className, text) {
    var node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined && text !== null) node.textContent = text;
    return node;
  }
  function safeUrl(value) {
    try {
      var u = new URL(value, window.location.origin);
      if (u.protocol === 'http:' || u.protocol === 'https:') return u.href;
    } catch (e) {}
    return null;
  }
  function domainOf(value) {
    try { return new URL(value).hostname.replace(/^www\./, ''); } catch (e) { return String(value || 'unknown'); }
  }
  function hashString(text) {
    var h = 0;
    for (var i = 0; i < text.length; i++) h = ((h << 5) - h + text.charCodeAt(i)) | 0;
    return Math.abs(h);
  }
  function markStyle(domain) {
    var hue = hashString(domain || 'site') % 360;
    return 'background: hsla(' + hue + ', 72%, 56%, 0.18); color: hsl(' + hue + ', 85%, 74%);';
  }
  function pct(level) {
    if (level === null || level === undefined || !isFinite(Number(level))) return null;
    return Math.max(0, Math.min(100, Math.round(Number(level) * 100)));
  }

  function showPairError(message) {
    var box = $('pairError');
    if (!message) { show(box, false); box.textContent = ''; return; }
    box.textContent = message;
    show(box, true);
  }
  function showBanner(message) {
    var box = $('errorBanner');
    if (!message) { show(box, false); box.textContent = ''; return; }
    box.textContent = message;
    show(box, true);
  }
  function setLandingVisible(visible) {
    show($('landing'), visible);
    show($('dashboard'), !visible);
    show($('topActions'), !visible && !!state.payload);
  }
  function setRefreshing(active) {
    state.refreshing = active;
    var icon = $('refreshIcon');
    if (icon) icon.classList.toggle('spin', active);
    var btn = $('refreshBtn');
    if (btn) btn.disabled = active;
    var main = $('refreshBtnMain');
    if (main) main.disabled = active;
  }

  function scheduleRefresh() {
    if (state.timer) clearTimeout(state.timer);
    state.timer = setTimeout(function () {
      if (state.code && document.visibilityState === 'visible') refresh(true);
      else scheduleRefresh();
    }, REFRESH_MS);
  }

  function updateUrl(code) {
    try {
      var url = new URL(window.location.href);
      if (code) url.searchParams.set('code', code); else url.searchParams.delete('code');
      window.history.replaceState(null, '', url.toString());
    } catch (e) {}
  }

  async function connect(rawCode, options) {
    options = options || {};
    var code = normalizeCode(rawCode);
    if (code.length !== 8) {
      showPairError('Enter the full 8-character code from the monitored phone.');
      $('codeInput').focus();
      return;
    }
    if (state.loading) return;
    state.loading = true;
    showPairError('');
    var btn = $('connectBtn');
    var oldLabel = btn.textContent;
    btn.disabled = true;
    btn.textContent = 'Connecting…';
    try {
      var res = await fetch('/v1/view/' + encodeURIComponent(code), { headers: { 'Accept': 'application/json' }, cache: 'no-store' });
      var data = null;
      try { data = await res.json(); } catch (e) {}
      if (!res.ok) {
        var err = new Error((data && data.error) || 'Could not reach that phone. Check the code and try again.');
        err.status = res.status;
        throw err;
      }
      state.code = code;
      state.payload = data;
      if (!options.fromStored) {
        try { localStorage.setItem('phonewatch_code', code); } catch (e) {}
      }
      updateUrl(code);
      setLandingVisible(false);
      $('codeInput').value = formatCode(code);
      render();
      scheduleRefresh();
    } catch (error) {
      if (state.payload && state.code === code) {
        showBanner('Could not refresh right now: ' + error.message);
      } else {
        showPairError(error.message || 'Something went wrong. Try again.');
        if (!options.fromStored) {
          setLandingVisible(true);
        } else if (error.status === 404) {
          try { localStorage.removeItem('phonewatch_code'); } catch (e) {}
          showPairError('That saved code is no longer paired: ' + error.message);
          setLandingVisible(true);
          show($('topActions'), false);
        }
      }
    } finally {
      state.loading = false;
      btn.disabled = false;
      btn.textContent = oldLabel;
    }
  }

  async function refresh(silent) {
    if (!state.code || state.loading || state.refreshing) return;
    if (!silent) setRefreshing(true);
    try {
      var res = await fetch('/v1/view/' + encodeURIComponent(state.code), { headers: { 'Accept': 'application/json' }, cache: 'no-store' });
      var data = null;
      try { data = await res.json(); } catch (e) {}
      if (!res.ok) throw new Error((data && data.error) || 'Could not refresh.');
      state.payload = data;
      showBanner('');
      render();
    } catch (error) {
      if (!silent) showBanner('Could not refresh right now: ' + error.message);
    } finally {
      setRefreshing(false);
      scheduleRefresh();
    }
  }

  function render() {
    var payload = state.payload;
    if (!payload) return;
    var device = payload.device || {};
    var snap = payload.snapshot || null;
    var lastSeen = parseDate(device.lastSeenAt) || (snap && parseDate(snap.capturedAt)) || null;
    var age = lastSeen ? Math.max(0, Date.now() - lastSeen.getTime()) : Infinity;

    setText('codeChip', formatCode(state.code));
    setText('deviceName', device.name || 'Monitored phone');
    var model = device.model || 'iPhone';
    var sub = model;
    if (snap && snap.device && snap.device.systemVersion) sub = (snap.device.model || model) + ' · ' + (snap.device.systemName || 'iOS') + ' ' + snap.device.systemVersion;
    sub += ' · ' + (lastSeen ? 'Last seen ' + timeAgo(lastSeen) : 'Not synced yet');
    setText('deviceSub', sub);

    var pill = $('statusPill');
    pill.className = 'status-pill';
    if (!snap) { pill.textContent = 'Waiting'; }
    else if (age <= 5 * 60 * 1000) { pill.classList.add('live'); pill.textContent = 'Live'; }
    else if (age <= 60 * 60 * 1000) { pill.classList.add('recent'); pill.textContent = 'Recent'; }
    else { pill.classList.add('offline'); pill.textContent = 'Offline'; }

    show($('waitingCard'), !snap);
    show($('dashGrid'), !!snap);
    show($('refreshBtnMain'), !!snap);
    $('refreshBtnMain').style.visibility = snap ? 'visible' : 'hidden';
    if (!snap) {
      setText('waitingText', 'Waiting for the first sync from ' + (device.name || 'the monitored phone') + '. Open PhoneWatch on that phone and keep it nearby.');
      return;
    }

    renderBattery(snap);
    renderScreenTime(snap.screenTime || {});
    renderLocation(snap.location || null);
    renderVisits(Array.isArray(snap.browsing) ? snap.browsing : []);
    renderRhythm(Array.isArray(snap.heartbeats) ? snap.heartbeats : []);
    renderDetails(snap, device, lastSeen);
  }

  function renderBattery(snap) {
    var battery = snap.battery || {};
    var level = pct(battery.level);
    var stateName = String(battery.state || 'unknown').toLowerCase();
    var stateLabel = stateName === 'charging' ? 'Charging' : stateName === 'full' ? 'Fully charged' : stateName === 'unplugged' ? 'On battery' : 'Battery state unknown';
    var numeric = level === null ? '—' : level + '%';
    setText('batteryNumber', numeric);
    setText('batteryState', stateLabel);
    var ring = $('batteryRing');
    var ratio = level === null ? 0 : level / 100;
    ring.style.strokeDasharray = String(RING_CIRCUMFERENCE);
    ring.style.strokeDashoffset = String(RING_CIRCUMFERENCE * (1 - ratio));
    ring.setAttribute('class', 'ring-value' + (level !== null && level <= 20 && stateName !== 'charging' && stateName !== 'full' ? ' bad' : level !== null && level <= 35 && stateName !== 'charging' && stateName !== 'full' ? ' warn' : ''));

    var chip = $('batteryChip');
    chip.className = 'chip ' + (level === null ? '' : level <= 20 && stateName !== 'charging' ? 'bad' : level <= 35 && stateName !== 'charging' ? 'warn' : 'good');
    chip.textContent = stateName === 'charging' ? 'Charging' : stateName === 'full' ? 'Full' : level === null ? 'No data' : level <= 20 ? 'Low' : 'Healthy';

    var chips = $('batteryChips');
    chips.textContent = '';
    if (battery.isLowPowerMode) { var lp = el('span', 'chip warn', 'Low Power Mode on'); chips.appendChild(lp); }
    else { chips.appendChild(el('span', 'chip', 'Low Power Mode off')); }
    if (snap.device && snap.device.thermalState) {
      var thermal = String(snap.device.thermalState).toLowerCase();
      if (thermal !== 'nominal') {
        chips.appendChild(el('span', 'chip ' + (thermal === 'critical' || thermal === 'serious' ? 'bad' : 'warn'), 'Device ' + thermal));
      }
    }
    if (chips.children.length === 0) chips.appendChild(el('span', 'chip', 'Normal'));
  }

  function renderScreenTime(screen) {
    setText('screenToday', formatDuration(screen.todaySeconds));
    var daily = Array.isArray(screen.daily) ? screen.daily.slice(-7) : [];
    var max = 1;
    daily.forEach(function (d) { var v = Number(d.seconds) || 0; if (v > max) max = v; });
    var weekTotal = daily.reduce(function (sum, d) { return sum + (Number(d.seconds) || 0); }, 0);
    setText('weekChip', daily.length ? formatDuration(weekTotal) + ' this week' : 'No history yet');
    var bars = $('screenBars');
    bars.textContent = '';
    if (!daily.length) {
      bars.appendChild(el('div', 'empty-state', 'Daily screen time will build up as PhoneWatch is used.'));
      return;
    }
    var todayKey = dayKey(new Date());
    daily.forEach(function (d) {
      var seconds = Number(d.seconds) || 0;
      var parts = String(d.date || '').split('-');
      var date = parts.length === 3 ? new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2])) : null;
      var isToday = d.date === todayKey;
      var col = el('div', 'bar-col' + (isToday ? ' today' : ''));
      col.title = (date ? date.toLocaleDateString([], { weekday: 'long', month: 'short', day: 'numeric' }) : d.date) + ': ' + formatDuration(seconds);
      var track = el('div', 'bar-track');
      var fill = el('div', 'bar-fill');
      fill.style.height = Math.max(4, Math.round((seconds / max) * 100)) + '%';
      track.appendChild(fill);
      var label = el('span', 'bar-label', date ? date.toLocaleDateString([], { weekday: 'narrow' }) : '·');
      col.appendChild(track);
      col.appendChild(label);
      bars.appendChild(col);
    });
  }

  function renderLocation(location) {
    var valid = location && isFinite(Number(location.latitude)) && isFinite(Number(location.longitude));
    show($('mapPlaceholder'), !valid);
    show($('mapFrame'), !!valid);
    show($('mapDrift'), !!valid);
    show($('mapsLink'), !!valid);
    if (!valid) {
      setText('locationName', 'No location yet');
      setText('locationCoords', 'Open PhoneWatch on the other phone and allow location access.');
      setText('locationUpdated', '');
      setText('locationChip', 'Waiting');
      $('locationChip').className = 'chip';
      return;
    }
    var lat = Number(location.latitude);
    var lon = Number(location.longitude);
    var dLat = 0.008, dLon = 0.012;
    var bbox = [lon - dLon, lat - dLat, lon + dLon, lat + dLat].map(function (n) { return n.toFixed(5); }).join(',');
    var frame = $('mapFrame');
    var nextSrc = 'https://www.openstreetmap.org/export/embed.html?bbox=' + encodeURIComponent(bbox) + '&layer=mapnik&marker=' + encodeURIComponent(lat.toFixed(5) + ',' + lon.toFixed(5));
    if (frame.getAttribute('data-src') !== nextSrc) { frame.src = nextSrc; frame.setAttribute('data-src', nextSrc); }
    var updated = parseDate(location.updatedAt);
    var place = location.placeName && String(location.placeName).trim() ? String(location.placeName) : 'Location shared';
    setText('locationName', place);
    setText('locationCoords', Math.abs(lat).toFixed(5) + '° ' + (lat >= 0 ? 'N' : 'S') + ' · ' + Math.abs(lon).toFixed(5) + '° ' + (lon >= 0 ? 'E' : 'W'));
    setText('locationUpdated', updated ? 'Updated ' + timeAgo(updated) : '');
    setText('mapDriftText', updated ? 'Updated ' + timeAgo(updated) : 'Location shared');
    var chip = $('locationChip');
    var fresh = updated && (Date.now() - updated.getTime()) <= 15 * 60 * 1000;
    chip.className = 'chip ' + (fresh ? 'good' : 'warn');
    chip.textContent = updated ? timeAgo(updated) : 'Shared';
    var link = $('mapsLink');
    link.href = 'https://maps.apple.com/?ll=' + encodeURIComponent(lat.toFixed(6) + ',' + lon.toFixed(6)) + '&q=' + encodeURIComponent(place);
  }

  function renderVisits(visits) {
    var list = $('visitList');
    list.textContent = '';
    var sorted = visits.slice().sort(function (a, b) {
      return (parseDate(b.visitedAt) ? parseDate(b.visitedAt).getTime() : 0) - (parseDate(a.visitedAt) ? parseDate(a.visitedAt).getTime() : 0);
    }).slice(0, 60);
    show($('webEmpty'), sorted.length === 0);
    setText('webCount', sorted.length ? sorted.length + (sorted.length === 1 ? ' page' : ' pages') : '');
    if (!sorted.length) return;
    var today = new Date();
    var todayCount = sorted.filter(function (v) { var d = parseDate(v.visitedAt); return d && dayKey(d) === dayKey(today); }).length;
    setText('webCount', sorted.length + ' shown · ' + todayCount + ' today');
    var lastDay = null;
    sorted.forEach(function (visit) {
      var when = parseDate(visit.visitedAt) || new Date(0);
      var key = dayKey(when);
      if (key !== lastDay) {
        list.appendChild(el('div', 'day-heading', dayHeading(when)));
        lastDay = key;
      }
      var url = safeUrl(visit.url);
      var row = document.createElement(url ? 'a' : 'div');
      row.className = 'visit';
      if (url) { row.href = url; row.target = '_blank'; row.rel = 'noopener noreferrer'; }
      var domain = visit.domain ? String(visit.domain) : domainOf(visit.url || '');
      domain = domain.replace(/^www\./, '');
      var mark = el('span', 'site-mark', (domain.charAt(0) || '?').toUpperCase());
      mark.style.cssText = markStyle(domain);
      var main = el('span', 'visit-main');
      var title = visit.title && String(visit.title).trim() ? String(visit.title).trim() : domain;
      main.appendChild(el('span', 'visit-title', title));
      var meta = domain;
      try {
        var u = new URL(visit.url);
        if (u.pathname && u.pathname !== '/') meta += u.pathname.length > 34 ? u.pathname.slice(0, 34) + '…' : u.pathname;
      } catch (e) {}
      main.appendChild(el('span', 'visit-domain', meta));
      row.appendChild(mark);
      row.appendChild(main);
      row.appendChild(el('span', 'visit-time', clockTime(visit.visitedAt)));
      list.appendChild(row);
    });
  }

  function renderRhythm(heartbeats) {
    var wrap = $('rhythmContent');
    wrap.textContent = '';
    var chip = $('rhythmChip');
    chip.className = 'chip';
    var points = heartbeats.map(function (h) {
      return { time: parseDate(h.timestamp), level: pct(h.batteryLevel) };
    }).filter(function (p) { return p.time && p.level !== null; }).sort(function (a, b) { return a.time - b.time; }).slice(-24);
    if (points.length < 2) {
      chip.textContent = points.length ? '1 sample' : 'No samples';
      var empty = el('div', 'empty-state');
      var icon = el('div', 'empty-icon');
      icon.innerHTML = '<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 12h4l2.2-6 4 12 2.2-6H21"/></svg>';
      empty.appendChild(icon);
      empty.appendChild(el('strong', '', 'Building a battery history'));
      empty.appendChild(el('span', '', 'Samples appear here as the monitored phone syncs.'));
      wrap.appendChild(empty);
      return;
    }
    var minTime = points[0].time.getTime();
    var maxTime = points[points.length - 1].time.getTime();
    var span = Math.max(1, maxTime - minTime);
    var levels = points.map(function (p) { return p.level; });
    var low = Math.min.apply(null, levels);
    var high = Math.max.apply(null, levels);
    chip.textContent = points.length + ' samples';
    var box = el('div', 'rhythm-wrap');
    var svgNS = 'http://www.w3.org/2000/svg';
    var svg = document.createElementNS(svgNS, 'svg');
    svg.setAttribute('viewBox', '0 0 320 128');
    svg.setAttribute('role', 'img');
    svg.setAttribute('aria-label', 'Battery level trend from ' + low + '% to ' + high + '%');
    [18, 64, 110].forEach(function (y) {
      var line = document.createElementNS(svgNS, 'line');
      line.setAttribute('x1', '6'); line.setAttribute('x2', '314');
      line.setAttribute('y1', String(y)); line.setAttribute('y2', String(y));
      line.setAttribute('class', 'rhythm-grid');
      svg.appendChild(line);
    });
    var coords = points.map(function (p) {
      var x = 8 + ((p.time.getTime() - minTime) / span) * 304;
      var y = 118 - (p.level / 100) * 100;
      return [x, y];
    });
    var poly = document.createElementNS(svgNS, 'polyline');
    poly.setAttribute('points', coords.map(function (c) { return c[0].toFixed(1) + ',' + c[1].toFixed(1); }).join(' '));
    poly.setAttribute('class', 'rhythm-line');
    svg.appendChild(poly);
    coords.forEach(function (c) {
      var dot = document.createElementNS(svgNS, 'circle');
      dot.setAttribute('cx', c[0].toFixed(1)); dot.setAttribute('cy', c[1].toFixed(1)); dot.setAttribute('r', '3.2');
      dot.setAttribute('class', 'rhythm-dot');
      svg.appendChild(dot);
    });
    box.appendChild(svg);
    wrap.appendChild(box);
    var labels = el('div', 'rhythm-labels');
    labels.appendChild(el('span', '', clockTime(points[0].time)));
    labels.appendChild(el('span', '', points[points.length - 1].time.toLocaleDateString([], { weekday: 'short' }) + ' ' + clockTime(points[points.length - 1].time)));
    box.appendChild(labels);
    var stats = el('div', 'rhythm-stats');
    stats.appendChild(el('span', 'chip', 'Low ' + low + '%'));
    stats.appendChild(el('span', 'chip', 'High ' + high + '%'));
    stats.appendChild(el('span', 'chip', 'Now ' + levels[levels.length - 1] + '%'));
    wrap.appendChild(stats);
  }

  function detailRow(label, valueNode) {
    var row = el('div', 'detail-row');
    row.appendChild(el('span', 'detail-label', label));
    if (typeof valueNode === 'string') row.appendChild(el('span', 'detail-value', valueNode));
    else row.appendChild(valueNode);
    return row;
  }

  function renderDetails(snap, device, lastSeen) {
    var d = snap.device || {};
    var network = snap.network || {};
    var details = $('detailList');
    details.textContent = '';
    setText('deviceChip', device.platform || 'iOS');
    details.appendChild(detailRow('Name', device.name || d.name || '—'));
    details.appendChild(detailRow('Model', d.model || device.model || '—'));
    details.appendChild(detailRow('Software', ((d.systemName || 'iOS') + ' ' + (d.systemVersion || '')).trim() || '—'));
    details.appendChild(detailRow('App version', device.appVersion || '—'));

    var total = Number(d.storageTotalBytes) || 0;
    var free = Number(d.storageFreeBytes) || 0;
    if (total > 0) {
      var used = Math.max(0, total - free);
      var usedPct = Math.max(0, Math.min(100, Math.round((used / total) * 100)));
      var storage = el('div', 'storage-wrap');
      var nums = el('div', 'storage-numbers');
      nums.appendChild(el('span', '', ''));
      var strong = el('strong', '', free > 0 ? formatBytes(free) + ' free' : '—');
      var usedLabel = el('span', '', '');
      usedLabel.appendChild(strong);
      usedLabel.appendChild(document.createTextNode(' of ' + formatBytes(total)));
      nums.textContent = '';
      nums.appendChild(el('span', '', usedPct + '% used'));
      nums.appendChild(usedLabel);
      var meter = el('div', 'meter');
      var bar = el('i', usedPct >= 90 ? 'critical' : usedPct >= 75 ? 'high' : '');
      bar.style.width = usedPct + '%';
      meter.appendChild(bar);
      storage.appendChild(nums);
      storage.appendChild(meter);
      details.appendChild(detailRow('Storage', storage));
    } else {
      details.appendChild(detailRow('Storage', '—'));
    }

    details.appendChild(detailRow('Time zone', d.timeZone || '—'));

    var status = $('statusList');
    status.textContent = '';
    var iface = String(network.interface || 'none').toLowerCase();
    var netLabel = iface === 'wifi' ? 'Wi-Fi' : iface === 'cellular' ? 'Cellular' : iface === 'wired' ? 'Wired' : iface === 'loopback' ? 'Local' : 'Offline';
    var netChip = $('networkChip');
    netChip.className = 'chip ' + (netLabel === 'Offline' ? 'bad' : network.isExpensive || network.isConstrained ? 'warn' : 'good');
    netChip.textContent = netLabel;
    status.appendChild(detailRow('Connection', netLabel + (network.isExpensive && netLabel !== 'Wi-Fi' ? ' · metered' : '')));
    status.appendChild(detailRow('Low Power Mode', (snap.battery && snap.battery.isLowPowerMode) ? 'On' : 'Off'));
    status.appendChild(detailRow('Device state', d.lowPowerMode ? 'Low power' : (d.thermalState ? String(d.thermalState).charAt(0).toUpperCase() + String(d.thermalState).slice(1) : 'Nominal')));
    status.appendChild(detailRow('Last seen', lastSeen ? timeAgo(lastSeen) : 'Never'));
    status.appendChild(detailRow('Captured', snap.capturedAt ? clockTime(snap.capturedAt) : '—'));
    setText('lastSyncInline', lastSeen ? new Date(lastSeen).toLocaleString([], { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' }) : 'Not synced yet');
  }

  function handleInput() {
    var input = $('codeInput');
    input.value = formatCode(input.value);
    if ($('pairError').hidden === false) showPairError('');
  }

  function bind() {
    $('codeInput').addEventListener('input', handleInput);
    $('pairForm').addEventListener('submit', function (event) {
      event.preventDefault();
      connect($('codeInput').value);
    });
    $('changeBtn').addEventListener('click', function () {
      if (state.timer) clearTimeout(state.timer);
      state.code = '';
      state.payload = null;
      try { localStorage.removeItem('phonewatch_code'); } catch (e) {}
      updateUrl('');
      $('codeInput').value = '';
      $('dashboard').hidden = true;
      $('landing').hidden = false;
      $('topActions').hidden = true;
      showBanner('');
      showPairError('');
      $('codeInput').focus();
    });
    $('refreshBtn').addEventListener('click', function () { refresh(false); });
    $('refreshBtnMain').addEventListener('click', function () { refresh(false); });
    $('waitingRetry').addEventListener('click', function () { refresh(false); });
    document.addEventListener('visibilitychange', function () {
      if (document.visibilityState === 'visible' && state.code) refresh(true);
    });
    window.addEventListener('beforeunload', function () { if (state.timer) clearTimeout(state.timer); });
  }

  function init() {
    bind();
    var params = new URLSearchParams(window.location.search);
    var fromUrl = normalizeCode(params.get('code') || '');
    var stored = '';
    try { stored = normalizeCode(localStorage.getItem('phonewatch_code') || ''); } catch (e) {}
    var code = fromUrl || stored;
    if (code.length === 8) {
      $('codeInput').value = formatCode(code);
      connect(code, { fromStored: true });
    } else {
      setLandingVisible(true);
    }
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
</script>
</body>
</html>`;
