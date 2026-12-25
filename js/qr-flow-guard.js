window.QrFlowGuard = (() => {
  const PARCEL_STORE_KEY = "qr_parcel_customer_v1";
  let parcelVerified = false;
  let startupPassed = false;
  let lastStatusCache = null;

  function getState() {
    return typeof window.__QR_GET_STATE__ === "function" ? window.__QR_GET_STATE__() : null;
  }

  function getMyDeviceId() {
    const st = getState();
    if (st && st.deviceId) return String(st.deviceId).trim();
    for (const k of ["qr_device_id", "device_id", "qrDeviceId"]) {
      const v = localStorage.getItem(k);
      if (v && v.trim()) return v.trim();
    }
    return "";
  }

  function showToastMsg(msg) {
    const el = document.getElementById("toast");
    if (!el) return;
    el.textContent = msg;
    el.classList.remove("hidden");
    clearTimeout(el._fgTimer);
    el._fgTimer = setTimeout(() => el.classList.add("hidden"), 3400);
  }

  function getSavedParcelInfo() {
    try {
      return JSON.parse(localStorage.getItem(PARCEL_STORE_KEY) || "null") || {};
    } catch {
      return {};
    }
  }

  function saveParcelInfo(name, phone) {
    try {
      localStorage.setItem(PARCEL_STORE_KEY, JSON.stringify({ name, phone }));
    } catch {}
    const nEl = document.getElementById("cust-name");
    const pEl = document.getElementById("cust-phone");
    if (nEl) nEl.value = name;
    if (pEl) pEl.value = phone;
  }

  function isValidParcelInfo(name, phone) {
    const cleanName = String(name || "").trim();
    const digits = String(phone || "").replace(/\D/g, "");
    return cleanName.length >= 2 && digits.length === 10;
  }

  function getActiveDineInTableName() {
    const st = getState();
    if (!st) return null;
    const owners = (st.tableStatusMap && st.tableStatusMap.owners) || (lastStatusCache && lastStatusCache.owners) || {};
    const myDev = getMyDeviceId();
    if (myDev) {
      for (const [tid, devs] of Object.entries(owners)) {
        if (Array.isArray(devs) && devs.includes(myDev)) {
          const found = (st.tables || []).find((t) => String(t.id) === String(tid));
          return found ? found.table_name : `Table ${tid}`;
        }
      }
    }
    return null;
  }

  function isTableLockedByOtherQr(tableId, statusMap) {
    const map = statusMap || (getState() && getState().tableStatusMap) || lastStatusCache;
    if (!map || !map.owners) return false;
    const owners = map.owners[String(tableId)];
    if (!Array.isArray(owners) || owners.length === 0) {
      return false; // Free OR Counter/Waiter running OR not ordered via QR yet -> OPEN
    }
    const myDev = getMyDeviceId();
    return !myDev || !owners.includes(myDev);
  }

  function injectGateUi() {
    if (document.getElementById("qr-startup-gate")) return;

    const wrap = document.createElement("div");
    wrap.innerHTML = `
      <section id="qr-startup-gate" class="qr-flow-overlay">
        <div class="qr-flow-card">
          <div class="qr-flow-badge">PURE VEG • CAFE ORDERING</div>
          <h2 id="fg-shop-title" class="qr-flow-title">Sapna Juice Centre</h2>
          <p class="qr-flow-sub">Order karne se pehle Cafe range (100m) verify karna zaroori hai.</p>

          <div id="fg-step-perms" class="qr-flow-panel">
            <div class="qr-perm-list">
              <div class="qr-perm-row">
                <span>📍</span>
                <div>
                  <strong>Location (GPS) Permission</strong>
                  <small>Sirf cafe ke 100m area ke andar order allow hoga</small>
                </div>
              </div>
              <div class="qr-perm-row">
                <span>🔔</span>
                <div>
                  <strong>Live Order Alerts</strong>
                  <small>Order status aur updates ke liye</small>
                </div>
              </div>
            </div>
            <div id="fg-perm-status" class="qr-flow-status neutral">Location allow karke aage badhein</div>
            <button id="fg-btn-allow-all" class="qr-flow-primary" type="button">📍 Allow Location &amp; Continue →</button>
          </div>

          <div id="fg-step-mode" class="qr-flow-panel hidden">
            <div id="fg-geo-verified-pill" class="qr-flow-status ok">📍 Cafe Location Verified</div>
            <p class="qr-flow-sub" style="margin-bottom:12px;">Aap kaise order karna chahte hain?</p>
            <div class="qr-mode-grid">
              <button id="fg-btn-mode-table" class="qr-mode-card" type="button">
                <span class="qr-mode-ico">🍽️</span>
                <strong>Table Order</strong>
                <small>Yahin baith kar khayein (Dine-In)</small>
              </button>
              <button id="fg-btn-mode-parcel" class="qr-mode-card parcel" type="button">
                <span class="qr-mode-ico">🛍️</span>
                <strong>Parcel / Takeaway</strong>
                <small>Pack karwake le jayein</small>
              </button>
            </div>
          </div>

          <div id="fg-step-parcel" class="qr-flow-panel hidden">
            <div class="qr-flow-step-head">
              <button id="fg-btn-parcel-back" class="qr-flow-back" type="button">← Back</button>
              <strong>🛍️ Parcel Details (Required)</strong>
            </div>
            <p class="qr-flow-sub" style="margin:6px 0 12px;">Parcel order ke liye apna Naam aur 10-digit Mobile Number daalein:</p>
            <div class="qr-flow-field">
              <label for="fg-parcel-name">Aapka Naam *</label>
              <input id="fg-parcel-name" type="text" placeholder="e.g. Rahul Sharma" autocomplete="name" />
            </div>
            <div class="qr-flow-field">
              <label for="fg-parcel-phone">Mobile Number (10 digits) *</label>
              <input id="fg-parcel-phone" type="tel" inputmode="numeric" maxlength="10" placeholder="e.g. 9876543210" autocomplete="tel" />
            </div>
            <div id="fg-parcel-err" class="qr-flow-status bad hidden"></div>
            <button id="fg-btn-parcel-go" class="qr-flow-primary" type="button">Menu Kholen &amp; Order Karein →</button>
          </div>
        </div>
      </section>
    `;
    document.body.appendChild(wrap.firstElementChild);

    // Add Back-to-Mode button inside Table First Screen
    const gateBody = document.querySelector("#table-first-screen .gate-card-body");
    if (gateBody && !document.getElementById("fg-btn-back-to-mode")) {
      const backBtn = document.createElement("button");
      backBtn.id = "fg-btn-back-to-mode";
      backBtn.type = "button";
      backBtn.className = "qr-back-mode-pill";
      backBtn.textContent = "← Table / Parcel Option Badlein";
      backBtn.onclick = () => openModeChoice();
      gateBody.insertBefore(backBtn, gateBody.firstChild);
    }

    // Sync shop title
    const syncTitle = () => {
      const src = document.getElementById("gate-shop-name") || document.getElementById("header-shop-name");
      const dst = document.getElementById("fg-shop-title");
      if (src && dst && src.textContent.trim()) dst.textContent = src.textContent.trim();
    };
    setInterval(syncTitle, 1200);
    syncTitle();

    wireGateEvents();
  }

  function showOnlyPanel(panelId) {
    const overlay = document.getElementById("qr-startup-gate");
    if (!overlay) return;
    overlay.classList.remove("hidden");
    ["fg-step-perms", "fg-step-mode", "fg-step-parcel"].forEach((id) => {
      const el = document.getElementById(id);
      if (el) el.classList.toggle("hidden", id !== panelId);
    });
  }

  function hideOverlay() {
    const overlay = document.getElementById("qr-startup-gate");
    if (overlay) overlay.classList.add("hidden");
  }

  function openModeChoice(verifiedText) {
    if (verifiedText) {
      const pill = document.getElementById("fg-geo-verified-pill");
      if (pill) pill.textContent = verifiedText;
    }
    showOnlyPanel("fg-step-mode");
  }

  function openParcelForm() {
    const activeTbl = getActiveDineInTableName();
    if (activeTbl) {
      showToastMsg(`🔒 Aapka ${activeTbl} active hai — bill settle hone tak Parcel band hai`);
      return;
    }
    const saved = getSavedParcelInfo();
    const nIn = document.getElementById("fg-parcel-name");
    const pIn = document.getElementById("fg-parcel-phone");
    const errEl = document.getElementById("fg-parcel-err");
    if (nIn && !nIn.value && saved.name) nIn.value = saved.name;
    if (pIn && !pIn.value && saved.phone) pIn.value = saved.phone;
    if (errEl) errEl.classList.add("hidden");
    showOnlyPanel("fg-step-parcel");
  }

  async function verifyPermissionsAndProceed(isAutoAttempt) {
    const statusEl = document.getElementById("fg-perm-status");
    const btn = document.getElementById("fg-btn-allow-all");
    if (btn && !isAutoAttempt) {
      btn.disabled = true;
      btn.textContent = "📍 Location verify ho rahi hai...";
    }
    if (statusEl) {
      statusEl.className = "qr-flow-status neutral";
      statusEl.textContent = "📍 Cafe range check ho raha hai...";
    }

    // Request optional notification permission inside user tap
    if (!isAutoAttempt && "Notification" in window && Notification.permission === "default") {
      try { Notification.requestPermission().catch(() => {}); } catch {}
    }

    let geoRes = { ok: true, openMode: true };
    if (window.QrAutoGeo && window.QrAutoGeo.refresh) {
      geoRes = await window.QrAutoGeo.refresh(true);
    }

    if (btn) {
      btn.disabled = false;
      btn.textContent = "📍 Allow Location & Continue →";
    }

    if (geoRes && (geoRes.ok || geoRes.openMode)) {
      startupPassed = true;
      const lbl = geoRes.openMode
        ? "📍 Ready to Order"
        : `📍 Cafe Verified (${geoRes.dRound}m / ${geoRes.radiusM}m)`;
      openModeChoice(lbl);
      return true;
    }

    if (statusEl) {
      statusEl.className = "qr-flow-status bad";
      if (geoRes && geoRes.dRound != null && geoRes.radiusM != null) {
        statusEl.textContent = `🚫 Aap cafe se ${geoRes.dRound}m door hain — Order sirf ${geoRes.radiusM}m range mein allow hai`;
      } else if (geoRes && geoRes.err && geoRes.err.code === 1) {
        statusEl.textContent = "📍 Location Permission Blocked — Browser/Safari Settings mein Location Allow karein";
      } else {
        statusEl.textContent = "📍 GPS detect nahi hua — Phone Location ON karke upar button tap karein";
      }
    }
    return false;
  }

  function wireGateEvents() {
    const allowBtn = document.getElementById("fg-btn-allow-all");
    if (allowBtn) {
      allowBtn.onclick = () => verifyPermissionsAndProceed(false);
    }

    const tableBtn = document.getElementById("fg-btn-mode-table");
    if (tableBtn) {
      tableBtn.onclick = () => {
        hideOverlay();
        const tScreen = document.getElementById("table-first-screen");
        if (tScreen) tScreen.classList.remove("hidden");
        decorateTableCards();
      };
    }

    const parcelBtn = document.getElementById("fg-btn-mode-parcel");
    if (parcelBtn) {
      parcelBtn.onclick = () => openParcelForm();
    }

    const backBtn = document.getElementById("fg-btn-parcel-back");
    if (backBtn) {
      backBtn.onclick = () => openModeChoice();
    }

    const phoneInput = document.getElementById("fg-parcel-phone");
    if (phoneInput) {
      phoneInput.addEventListener("input", () => {
        phoneInput.value = phoneInput.value.replace(/\D/g, "").slice(0, 10);
      });
    }

    const goBtn = document.getElementById("fg-btn-parcel-go");
    if (goBtn) {
      goBtn.onclick = () => {
        const name = (document.getElementById("fg-parcel-name") || {}).value || "";
        const phone = (document.getElementById("fg-parcel-phone") || {}).value || "";
        const errEl = document.getElementById("fg-parcel-err");

        if (!isValidParcelInfo(name, phone)) {
          if (errEl) {
            errEl.textContent = "⚠️ Kripya poora Naam aur 10-digit Mobile Number daalein";
            errEl.classList.remove("hidden");
          }
          return;
        }
        if (errEl) errEl.classList.add("hidden");
        saveParcelInfo(name.trim(), phone.replace(/\D/g, ""));
        parcelVerified = true;
        hideOverlay();
        const realTkBtn = document.getElementById("btn-gate-takeaway");
        if (realTkBtn) realTkBtn.click();
      };
    }

    // Intercept #btn-gate-takeaway if clicked directly from Table screen without Name/Phone
    const realTkBtn = document.getElementById("btn-gate-takeaway");
    if (realTkBtn) {
      realTkBtn.addEventListener("click", (ev) => {
        const activeTbl = getActiveDineInTableName();
        if (activeTbl) {
          ev.preventDefault();
          ev.stopImmediatePropagation();
          showToastMsg(`🔒 Aapka ${activeTbl} active hai — pehle table bill settle karein`);
          return;
        }
        if (!parcelVerified) {
          ev.preventDefault();
          ev.stopImmediatePropagation();
          openParcelForm();
        } else {
          parcelVerified = false;
        }
      }, true);
    }
  }

  function findTableIdFromElement(el) {
    if (!el) return null;
    for (const attr of ["data-table-id", "data-tid", "data-id", "data-table"]) {
      const v = el.getAttribute && el.getAttribute(attr);
      if (v) return v;
    }
    const st = getState();
    const txt = (el.textContent || "").trim().toLowerCase();
    if (st && Array.isArray(st.tables)) {
      const sorted = [...st.tables].sort((a, b) => String(b.table_name || "").length - String(a.table_name || "").length);
      for (const t of sorted) {
        const tn = String(t.table_name || "").trim().toLowerCase();
        if (tn && txt.includes(tn)) return String(t.id);
      }
    }
    return null;
  }

  function decorateTableCards() {
    const grid = document.getElementById("gate-table-grid");
    if (!grid) return;
    const st = getState();
    const map = (st && st.tableStatusMap) || lastStatusCache;
    if (!map || !map.owners) return;
    const myDev = getMyDeviceId();

    grid.querySelectorAll("button, .table-card, [data-table-id]").forEach((card) => {
      const tid = findTableIdFromElement(card);
      if (!tid) return;
      const owners = map.owners[String(tid)] || [];
      const lockedOther = owners.length > 0 && (!myDev || !owners.includes(myDev));
      const ownedByMe = owners.length > 0 && myDev && owners.includes(myDev);

      card.classList.toggle("qr-locked-by-other", lockedOther);
      card.classList.toggle("qr-owned-by-me", Boolean(ownedByMe));

      let badge = card.querySelector(".qr-lock-pill");
      if (lockedOther) {
        if (!badge) {
          badge = document.createElement("span");
          badge.className = "qr-lock-pill locked";
          card.appendChild(badge);
        }
        badge.textContent = "🔒 QR Locked";
      } else if (ownedByMe) {
        if (!badge) {
          badge = document.createElement("span");
          badge.className = "qr-lock-pill mine";
          card.appendChild(badge);
        }
        badge.textContent = "✓ Your Table";
      } else if (badge) {
        badge.remove();
      }
    });
  }

  function wireTableLockGuard() {
    const grid = document.getElementById("gate-table-grid");
    if (!grid) return;

    grid.addEventListener("click", (ev) => {
      const card = ev.target && ev.target.closest ? ev.target.closest("button, .table-card, [data-table-id]") : null;
      if (!card) return;
      const tid = findTableIdFromElement(card);
      if (!tid) return;
      if (isTableLockedByOtherQr(tid)) {
        ev.preventDefault();
        ev.stopImmediatePropagation();
        showToastMsg("🔒 Is table par dusre phone se QR order active hai — usi phone se open hoga");
      }
    }, true);

    if (window.MutationObserver) {
      new MutationObserver(() => decorateTableCards()).observe(grid, { childList: true, subtree: true });
    }
  }

  function wireModalScrollProtection() {
    const modalIds = ["cart-modal", "tracker-modal", "addon-modal", "menu-jump-modal", "waiter-call-modal"];
    const syncBodyLock = () => {
      const anyOpen = modalIds.some((id) => {
        const el = document.getElementById(id);
        return el && !el.classList.contains("hidden");
      });
      document.body.classList.toggle("qr-modal-open", anyOpen);
    };
    if (window.MutationObserver) {
      modalIds.forEach((id) => {
        const el = document.getElementById(id);
        if (el) new MutationObserver(syncBodyLock).observe(el, { attributes: true, attributeFilter: ["class"] });
      });
    }
    syncBodyLock();
  }

  function start() {
    injectGateUi();
    wireTableLockGuard();
    wireModalScrollProtection();

    // Keep fresh table statuses synced for lock badges
    const refreshStatuses = async () => {
      try {
        if (window.QrApi && window.QrApi.fetchTableStatuses) {
          lastStatusCache = await window.QrApi.fetchTableStatuses();
          const st = getState();
          if (st) st.tableStatusMap = lastStatusCache;
          decorateTableCards();
        }
      } catch {}
    };
    refreshStatuses();
    setInterval(refreshStatuses, 5000);

    // Wait briefly for boot() to settle; if thankyou/lock screen isn't open, show startup permission gate
    setTimeout(() => {
      const settled = document.getElementById("settled-thankyou-screen");
      const lockSc = document.getElementById("scan-lock-screen");
      const hasSpecialScreen =
        (settled && !settled.classList.contains("hidden")) ||
        (lockSc && !lockSc.classList.contains("hidden"));
      if (hasSpecialScreen) {
        hideOverlay();
        return;
      }
      if (!startupPassed) {
        showOnlyPanel("fg-step-perms");
      }
    }, 350);
  }

  return {
    start,
    isTableLockedByOtherQr,
    isValidParcelInfo,
    openParcelForm,
    openModeChoice,
    decorateTableCards
  };
})();

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", () => window.QrFlowGuard.start());
} else {
  window.QrFlowGuard.start();
}
