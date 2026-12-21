// Small helpers for the pages. The app works without this; it just makes forms nicer.
// Light / dark mode: "auto" follows the phone or computer setting
function setTheme(t) {
  try { if (t === "auto") localStorage.removeItem("theme"); else localStorage.setItem("theme", t); } catch (e) {}
  if (t === "auto") delete document.documentElement.dataset.theme; else document.documentElement.dataset.theme = t;
  document.querySelectorAll("[data-set-theme]").forEach(b => b.setAttribute("aria-pressed", b.dataset.setTheme === t));
}
function currentTheme() { return document.documentElement.dataset.theme || "auto"; }

document.addEventListener("DOMContentLoaded", () => {
  document.querySelectorAll("[data-theme-toggle]").forEach(b => b.addEventListener("click", () =>
    setTheme({ auto: "light", light: "dark", dark: "auto" }[currentTheme()])));
  document.querySelectorAll("[data-set-theme]").forEach(b => {
    b.setAttribute("aria-pressed", b.dataset.setTheme === currentTheme());
    b.addEventListener("click", () => setTheme(b.dataset.setTheme));
  });

  // Property switcher in the header
  const sw = document.getElementById("switch");
  if (sw) sw.addEventListener("change", () => {
    location.href = "/switch?pid=" + sw.value + "&next=" + encodeURIComponent(location.pathname + location.search);
  });

  // Ask before deleting
  document.querySelectorAll("form[data-confirm]").forEach(f =>
    f.addEventListener("submit", e => { if (!confirm(f.dataset.confirm)) e.preventDefault(); }));

  // Add/edit money form: show the right fields for Expense vs Income
  const entry = document.getElementById("entry");
  if (entry) {
    const update = () => {
      const kind = entry.querySelector("input[name=kind]:checked").value;
      entry.querySelectorAll("[data-kind]").forEach(el => {
        const on = el.dataset.kind === kind;
        el.classList.toggle("hide", !on);
        el.querySelectorAll("select,input").forEach(i => i.disabled = !on);
      });
      const cat = entry.querySelector("select[name=category_expense]");
      const cap = document.getElementById("capital");
      if (cap) cap.classList.toggle("hide", kind !== "expense" || cat.value !== "Capital improvement");
      const esc = document.getElementById("escrow-opt");
      if (esc) esc.classList.toggle("hide", kind !== "expense" || !["Property taxes", "Insurance"].includes(cat.value));
      // Heading, label and button words that follow the switch, e.g. data-kind-text="Add Expense|Add Income"
      entry.closest("section, main")?.querySelectorAll("[data-kind-text]").forEach(el =>
        el.textContent = el.dataset.kindText.split("|")[kind === "income" ? 1 : 0]);
      const hint = document.getElementById("cat-hint");
      const sel = entry.querySelector(`select[name=category_${kind}]`);
      if (hint && sel) hint.textContent = sel.selectedOptions[0]?.dataset.hint || "";
      const lease = entry.querySelector("select[name=lease_id]");
      const prop = document.getElementById("prop-field");
      if (prop && lease) prop.classList.toggle("hide", kind === "income" && !!lease.value);
    };
    entry.addEventListener("change", update);
    update();
    // Picking a tenant fills in rent as the category and the lease's rent as the amount
    const lease = entry.querySelector("select[name=lease_id]");
    if (lease) lease.addEventListener("change", () => {
      const o = lease.selectedOptions[0];
      const amt = entry.querySelector("input[name=amount]");
      if (o && o.dataset.rent && !amt.value) { amt.value = o.dataset.rent; amt.dispatchEvent(new Event("input")); }
      if (o && o.value) entry.querySelector("select[name=category_income]").value = "Rent";
      update();
    });
  }

  // Number fields accept numbers only. Money fields show a $ and add commas as you type, and fill in the
  // cents when you leave the field (45 -> 45.00). The server already ignores $ and commas when it saves.
  //   inputmode="decimal"     -> money (data-money="signed" also allows a leading minus for refunds)
  //   data-number="decimal"   -> a plain number with decimals, no $ (interest rate)
  //   type=number / inputmode="numeric" -> whole numbers only
  const cleanNumber = (v, mode) => {
    const minus = mode === "signed" && /^\s*-/.test(v) ? "-" : "";
    if (mode === "whole") return v.replace(/\D/g, "");
    v = v.replace(/[^\d.]/g, "");
    const dot = v.indexOf(".");
    if (dot >= 0) v = v.slice(0, dot + 1) + v.slice(dot + 1).replace(/\./g, "");
    if (mode === "decimal") return v;
    let [whole, cents] = v.split(".");
    whole = whole.replace(/^0+(?=\d)/, "").replace(/\B(?=(\d{3})+(?!\d))/g, ",");
    return minus + (cents === undefined ? whole : whole + "." + cents.slice(0, 2));
  };
  const kept = mode => mode === "whole" ? /\d/ : mode === "signed" ? /[\d.-]/ : /[\d.]/;
  const numberField = (inp, mode) => {
    const money = mode === "money" || mode === "signed";
    if (money && !inp.closest(".amount-input")) {               // show a $ inside the field
      const wrap = document.createElement("span");
      wrap.className = "money";
      inp.parentNode.insertBefore(wrap, inp);
      wrap.appendChild(inp);
    }
    inp.addEventListener("beforeinput", e => {                  // ignore letters and symbols as they're typed
      if (e.data && e.inputType === "insertText" && !kept(mode).test(e.data)) e.preventDefault();
    });
    inp.addEventListener("input", () => {                       // tidy pasted text, keep the cursor in place
      const before = inp.value;
      const after = cleanNumber(before, mode);
      if (after === before) return;
      let pos;
      try { pos = inp.selectionStart; } catch (e) {}
      const n = pos == null ? after.length : [...before.slice(0, pos)].filter(c => kept(mode).test(c)).length;
      inp.value = after;
      let i = 0, seen = 0;
      while (i < after.length && seen < n) { if (kept(mode).test(after[i])) seen++; i++; }
      try { inp.setSelectionRange(i, i); } catch (e) {}
    });
    if (money) inp.addEventListener("blur", () => {
      const raw = inp.value.replace(/,/g, "");
      if (!/\d/.test(raw)) { inp.value = ""; return; }
      inp.value = cleanNumber(Number(raw).toFixed(2), mode);
    });
    if (inp.value) inp.value = cleanNumber(inp.value, mode);
  };
  document.querySelectorAll("input[inputmode=decimal], input[data-number], input[type=number], input[inputmode=numeric]").forEach(inp =>
    numberField(inp, inp.dataset.number || inp.dataset.money ||
      (inp.type === "number" || inp.inputMode === "numeric" ? "whole" : "money")));

  // A dropdown with "Other…" shows a box to type your own (e.g. Loan type)
  document.querySelectorAll("select[data-other]").forEach(sel => {
    const box = document.getElementById(sel.dataset.other);
    const show = () => {
      const on = sel.value === "__other";
      box.classList.toggle("hide", !on);
      box.querySelector("input").disabled = !on;
    };
    sel.addEventListener("change", () => { show(); if (sel.value === "__other") box.querySelector("input").focus(); });
    show();
  });

  // Copy buttons (works on plain http:// too, where the clipboard API isn't allowed)
  document.querySelectorAll("[data-copy]").forEach(b => b.addEventListener("click", async () => {
    const field = document.getElementById(b.dataset.copy);
    let ok = false;
    try { await navigator.clipboard.writeText(field.value); ok = true; } catch (e) {}
    if (!ok) { field.focus(); field.select(); try { ok = document.execCommand("copy"); } catch (e) {} }
    const label = b.textContent;
    b.textContent = ok ? "Copied" : "Select and copy";
    setTimeout(() => b.textContent = label, 2000);
  }));

  // Show the "Mark done" form for a maintenance task
  document.querySelectorAll("[data-toggle]").forEach(b => b.addEventListener("click", () => {
    const el = document.getElementById(b.dataset.toggle);
    el.classList.toggle("hide");
    const first = el.querySelector("input:not([type=hidden])");
    if (first && !el.classList.contains("hide")) first.focus();
  }));
});
