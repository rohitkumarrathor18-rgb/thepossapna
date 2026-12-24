(() => {
  const state = {
    shopName: "",
    zones: [],
    tables: [],
    menuItems: [],
    addonsByCat: {},
    globalAddons: [],
    activeCategory: "All",
    searchQuery: "",
    cart: [],
    orderMode: "DINE_IN",
    activeZone: "",
    selectedTable: null,
    myOrders: [],
    deviceId: "",
    deviceInfo: "",
    isScanUnlocked: false,
    didInitScanCleanup: false,
    isSettledExit: false,
    settledTimer: null,
    geofence: null,
    lastWaiterCallAt: 0,
    tableStatusMap: { running: {}, pending: {}, owners: {} }
  };

  function showToast(msg) {
    const t = document.getElementById("toast");
    t.textContent = msg;
    t.classList.remove("hidden");
    clearTimeout(t._timer);
    t._timer = setTimeout(() => t.classList.add("hidden"), 2600);
  }

  function checkAndConsumeScanToken() {
    const cfg = window.QR_CONFIG || {};
    const paramName = cfg.SCAN_PARAM || "qr";
    const expected = String(cfg.SCAN_TOKEN || "sapna").toLowerCase();
    const params = new URLSearchParams(window.location.search);
    const val = (params.get(paramName) || "").trim().toLowerCase();
    const legacyScan = (params.get("scan") || "").trim().toLowerCase();

    const valid = val === expected || legacyScan === "1" || legacyScan === expected;
    if (valid) {
      // Immediately strip ?qr=sapna from URL so reopening/bookmarking requires scanning again
      const cleanUrl = window.location.pathname;
      window.history.replaceState({}, document.title, cleanUrl);
      return true;
    }
    return false;
  }

  function updateTablePill() {
    const pill = document.getElementById("selected-table-pill");
    if (state.orderMode === "TAKEAWAY") {
      pill.textContent = "🛍️ Takeaway";
    } else if (state.selectedTable) {
      pill.textContent = `🪑 ${state.selectedTable.table_name}`;
    } else {
      pill.textContent = "Select Table";
    }
  }

  async function refreshTableStatuses() {
    try {
      state.tableStatusMap = await window.QrApi.fetchTableStatuses();
      if (!document.getElementById("table-first-screen").classList.contains("hidden")) {
        renderTableGate();
      }
    } catch (e) {
      console.warn("Table status refresh error:", e);
    }
  }

  function openTableFirstGate() {
    state.cart = []; // clear on table switch
    document.getElementById("main-app").classList.add("hidden");
    document.getElementById("table-first-screen").classList.remove("hidden");
    document.getElementById("gate-shop-name").textContent = state.shopName;
    renderTableGate();
    refreshTableStatuses();
  }

  function enterMenuView() {
    document.getElementById("table-first-screen").classList.add("hidden");
    document.getElementById("main-app").classList.remove("hidden");
    refreshUI();
  }

  function renderTableGate() {
    const zTabs = document.getElementById("gate-zone-tabs");
    if (zTabs) {
      zTabs.innerHTML = "";
      zTabs.classList.add("hidden");
    }

    const grid = document.getElementById("gate-table-grid");
    let legend = document.getElementById("gate-status-legend");
    if (!legend && grid && grid.parentNode) {
      legend = document.createElement("div");
      legend.id = "gate-status-legend";
      legend.className = "table-legend";
      grid.parentNode.insertBefore(legend, grid);
    }
    if (legend) {
      legend.innerHTML = `
        <span class="legend-item"><i class="tbl-dot dot-free"></i>Free</span>
        <span class="legend-item"><i class="tbl-dot dot-running"></i>Running</span>
        <span class="legend-item"><i class="tbl-dot dot-pending"></i>QR Pending</span>
        <span class="legend-item"><i class="tbl-dot dot-mine"></i>Your Table</span>
      `;
    }

    const myActiveTableIds = new Set(
      (state.myOrders || [])
        .filter((o) => {
          const st = String(o.status || "").toUpperCase();
          return o.physical_table_id != null && (st === "PENDING" || st === "ACCEPTED");
        })
        .map((o) => String(o.physical_table_id))
    );

    const runningMap = (state.tableStatusMap && state.tableStatusMap.running) || {};
    const pendingMap = (state.tableStatusMap && state.tableStatusMap.pending) || {};
    const ownersMap = (state.tableStatusMap && state.tableStatusMap.owners) || {};

    const allTables = [...state.tables].sort((a, b) =>
      String(a.table_name || "").localeCompare(String(b.table_name || ""), undefined, {
        numeric: true,
        sensitivity: "base"
      })
    );

    grid.innerHTML = allTables
      .map((t) => {
        const tid = String(t.id);
        const isSel =
          state.orderMode === "DINE_IN" &&
          state.selectedTable &&
          String(state.selectedTable.id) === tid;
        const isRunning = Boolean(runningMap[tid]);
        const isPending = Boolean(pendingMap[tid]);
        const ownerDevices = Array.isArray(ownersMap[tid]) ? ownersMap[tid] : [];
        const isMine =
          (isRunning || isPending) &&
          (ownerDevices.includes(state.deviceId) || myActiveTableIds.has(tid));
        const isLockedForThisDevice = false;

        let statusClass = "is-free";
        let dotClass = "dot-free";
        let statusLabel = "Free";
        let iconChar = "🍽️";

        if (isMine) {
          statusClass = "is-mine";
          dotClass = "dot-mine";
          statusLabel = isPending ? "Your Order" : "Your Table";
          iconChar = "🍽️";
        } else if (isRunning) {
          statusClass = "is-running";
          dotClass = "dot-running";
          statusLabel = "Running";
          iconChar = "🍽️";
        } else if (isPending) {
          statusClass = "is-pending";
          dotClass = "dot-pending";
          statusLabel = "QR Pending";
          iconChar = "🍽️";
        }

        return `
          <button class="table-btn ${statusClass} ${isSel && !isLockedForThisDevice ? "selected" : ""}" data-gtid="${t.id}" data-locked="${isLockedForThisDevice ? "1" : "0"}" type="button">
            <span class="tbl-icon">${iconChar}</span>
            <span class="tbl-name">${window.QrMenu.escapeHtml(t.table_name)}</span>
            <span class="tbl-status"><i class="tbl-dot ${dotClass}"></i>${statusLabel}</span>
          </button>`;
      })
      .join("");

    grid.querySelectorAll("[data-gtid]").forEach((b) => {
      b.onclick = () => {
        const tbl = state.tables.find((t) => String(t.id) === b.dataset.gtid);
        if (!tbl) return;

        if (b.dataset.locked === "1") {
          b.classList.remove("shake");
          void b.offsetWidth;
          b.classList.add("shake");
          showToast(`🔒 ${tbl.table_name} abhi Running hai — sirf pehle order wale mobile se open hogi`);
          return;
        }

        const tid = String(tbl.id);
        const isRunning = Boolean(runningMap[tid]);
        state.orderMode = "DINE_IN";
        state.selectedTable = tbl;
        enterMenuView();
        showToast(isRunning ? `${tbl.table_name} opened (Running Table)` : `${tbl.table_name} selected`);
      };
    });
  }

  function addToCart(item, addons = [], note = "") {
    const addonKey = addons.map((a) => a.name).sort().join("|");
    const key = `${item.id}__${addonKey}__${note}`;
    const unitPrice = item.price + addons.reduce((s, a) => s + a.price, 0);
    const existing = state.cart.find((c) => c.key === key);
    if (existing) {
      existing.qty += 1;
    } else {
      state.cart.push({ key, item, qty: 1, addons, note, unitPrice });
    }
    refreshUI();
  }

  function decSimpleItem(itemId) {
    const idx = state.cart.findIndex((c) => String(c.item.id) === String(itemId));
    if (idx === -1) return;
    state.cart[idx].qty -= 1;
    if (state.cart[idx].qty <= 0) state.cart.splice(idx, 1);
    refreshUI();
  }

  const cartHandlers = {
    onChangeQty: (idx, delta) => {
      state.cart[idx].qty += delta;
      if (state.cart[idx].qty <= 0) state.cart.splice(idx, 1);
      refreshUI();
    },
    onEditCartAddons: (idx) => {
      const entry = state.cart[idx];
      if (!entry) return;
      const available = window.QrMenu.getAddonsForItem(state, entry.item);
      window.QrMenu.openAddonSheet(
        entry.item,
        available,
        { selectedAddons: entry.addons, note: entry.note, isEdit: true },
        (item, selected, note) => {
          const addonKey = selected.map((a) => a.name).sort().join("|");
          entry.addons = selected;
          entry.note = note;
          entry.key = `${item.id}__${addonKey}__${note}`;
          entry.unitPrice = item.price + selected.reduce((s, a) => s + a.price, 0);
          refreshUI();
          showToast("Add-ons updated");
        }
      );
    }
  };

  function refreshUI() {
    updateTablePill();
    window.QrMenu.renderCategories(state, (cat) => {
      state.activeCategory = cat;
      refreshUI();
    });
    window.QrMenu.renderMenu(state, {
      onQuickAdd: (item) => addToCart(item),
      onQuickDec: (id) => decSimpleItem(id),
      onAddConfigured: (item, addons, note) => {
        addToCart(item, addons, note);
        showToast(`Added ${item.item_name}`);
      }
    });
    window.QrCart.renderCartBar(state);
    if (!document.getElementById("cart-modal").classList.contains("hidden")) {
      window.QrCart.renderCheckoutSheet(state, cartHandlers);
    }
  }

  function closeCustomerPage() {
    clearInterval(state.settledTimer);
    try {
      window.open("", "_self");
      window.close();
    } catch {}
    setTimeout(() => {
      try {
        window.location.replace("about:blank");
      } catch {
        document.body.innerHTML =
          '<div style="min-height:100vh;display:flex;align-items:center;justify-content:center;font-family:sans-serif;color:#334155;padding:24px;text-align:center;"><div><h2 style="margin-bottom:8px;">Thank You!</h2><p>Your bill is settled. You may close this browser tab.</p></div></div>';
      }
    }, 150);
  }

  function triggerBillSettledExit(settledOrders) {
    if (state.isSettledExit) return;
    state.isSettledExit = true;

    window.QrTracker.ackSettledIds(settledOrders.map((o) => o.id));
    window.QrTracker.clearSavedOrderIds();
    state.cart = [];

    [
      "main-app",
      "table-first-screen",
      "scan-lock-screen",
      "cart-modal",
      "tracker-modal",
      "addon-modal"
    ].forEach((id) => {
      const el = document.getElementById(id);
      if (el) el.classList.add("hidden");
    });

    const shopLabel = state.shopName || (window.QR_CONFIG && window.QR_CONFIG.DEFAULT_SHOP_NAME) || "Thank You";
    document.title = `Thank You • ${shopLabel}`;
    const shopEl = document.getElementById("settled-shop-name");
    if (shopEl) shopEl.textContent = shopLabel;

    const summaryEl = document.getElementById("settled-summary");
    if (summaryEl && settledOrders.length) {
      const tables = Array.from(
        new Set(settledOrders.map((o) => o.order_type || o.table_name).filter(Boolean))
      ).join(", ");
      const totalAmt = settledOrders.reduce((s, o) => s + Number(o.total_amount || 0), 0);
      summaryEl.textContent = `${tables}${totalAmt > 0 ? ` • Paid ₹${totalAmt}` : ""}`;
      summaryEl.classList.remove("hidden");
    }

    const screen = document.getElementById("settled-thankyou-screen");
    if (screen) screen.classList.remove("hidden");

    const closeBtn = document.getElementById("btn-close-settled");
    if (closeBtn) closeBtn.onclick = closeCustomerPage;

    let secs = 6;
    const cdEl = document.getElementById("settled-countdown");
    if (cdEl) cdEl.textContent = `Closing this page in ${secs} seconds...`;

    state.settledTimer = setInterval(() => {
      secs -= 1;
      if (secs <= 0) {
        closeCustomerPage();
      } else if (cdEl) {
        cdEl.textContent = `Closing this page in ${secs} second${secs > 1 ? "s" : ""}...`;
      }
    }, 1000);
  }

  async function refreshTrackerOrders(options = {}) {
    if (state.isSettledExit) return;
    try {
      const savedIds = window.QrTracker.loadSavedIds();
      const rawOrders = await window.QrApi.fetchDeviceOrders(state.deviceId, savedIds);

      // Fresh QR scan: hide previously rejected orders & silently ack old past-visit settled bills
      if (options.isFreshScanBoot && !state.didInitScanCleanup) {
        state.didInitScanCleanup = true;
        const oldRejected = rawOrders
          .filter((o) => String(o.status || "").toUpperCase() === "REJECTED")
          .map((o) => o.id);
        if (oldRejected.length) {
          window.QrTracker.dismissRejectedIds(oldRejected);
        }
        const oldSettled = rawOrders
          .filter((o) => String(o.status || "").toUpperCase() === "SETTLED")
          .map((o) => o.id);
        if (oldSettled.length) {
          window.QrTracker.ackSettledIds(oldSettled);
        }
      }

      const ackedSettled = window.QrTracker.getSettledAckIds();
      const unackedSettled = rawOrders.filter(
        (o) => String(o.status || "").toUpperCase() === "SETTLED" && !ackedSettled.has(String(o.id))
      );
      const hasActiveLiveOrders = rawOrders.some((o) => {
        const st = String(o.status || "").toUpperCase();
        return st === "PENDING" || st === "ACCEPTED";
      });

      // If Counter settled the bill (and no new active orders are open), show Formal Thank You & close page
      if (unackedSettled.length && !hasActiveLiveOrders) {
        triggerBillSettledExit(unackedSettled);
        return;
      }

      const dismissedRejected = window.QrTracker.getDismissedRejectedIds();
      const nowMs = Date.now();
      const visibleOrders = rawOrders.filter((o) => {
        const st = String(o.status || "").toUpperCase();
        // HIDE_CANCELLED_AND_STALE: Cancelled ya 8 ghante se purane orders live tracker mein na dikhein
        if (st === "CANCELLED") return false;
        const createdMs = o.created_at ? Date.parse(o.created_at) : 0;
        if (createdMs && (nowMs - createdMs) > 8 * 60 * 60 * 1000) return false;
        if (st === "SETTLED") return false;
        if (st === "REJECTED" && dismissedRejected.has(String(o.id))) return false;
        return true;
      });

      state.myOrders = visibleOrders;
      window.QrTracker.renderAllTrackers(visibleOrders);
    } catch (e) {
      console.warn("Tracker sync error:", e);
    }
  }


  function updateGeoStatusUi(kind, longText, shortText) {
    const gateBar = document.getElementById("gate-geo-bar");
    const menuPill = document.getElementById("menu-geo-pill");
    const cls = kind === "ok" ? "geo-ok" : kind === "bad" ? "geo-bad" : "geo-neutral";
    if (gateBar) {
      gateBar.className = "geo-status-bar " + cls;
      gateBar.textContent = longText;
    }
    if (menuPill) {
      menuPill.className = "geo-mini-pill " + cls;
      menuPill.textContent = shortText || longText;
    }
  }

  async function refreshLiveLocationStatus() {
    try {
      const freshGeo = window.QrApi.fetchCafeGeofence
        ? await window.QrApi.fetchCafeGeofence()
        : null;
      if (freshGeo) state.geofence = freshGeo;
    } catch {}

    const geo = state.geofence;
    if (!geo || geo.lat == null || geo.lng == null || Number.isNaN(geo.lat) || Number.isNaN(geo.lng)) {
      updateGeoStatusUi("neutral", "📍 Cafe GPS POS se set nahi hai (Open Mode)", "📍 GPS Off");
      return;
    }
    const radiusM = Number(geo.radiusM || 100) || 100;
    if (!navigator.geolocation) {
      updateGeoStatusUi("bad", "📍 Browser mein GPS support nahi hai (HTTPS Chrome/Safari use karein)", "📍 No GPS");
      return;
    }
    updateGeoStatusUi("neutral", "📍 Cafe location verify ho rahi hai...", "📍 Checking...");
    getSafariSafePosition((pos) => {
        const dist = haversineMeters(pos.coords.latitude, pos.coords.longitude, geo.lat, geo.lng);
        const accBuffer = Math.min(Number(pos.coords.accuracy || 0), 25);
        const effectiveDist = Math.max(0, dist - accBuffer);
        const dRound = Math.round(dist);
        if (effectiveDist <= radiusM) {
          updateGeoStatusUi("ok", `📍 Verified: Cafe ke andar (${dRound}m / ${radiusM}m)`, `📍 ${dRound}m ✓`);
        } else {
          updateGeoStatusUi("bad", `📍 Aap ${dRound}m door hain — Order sirf ${radiusM}m ke andar allow hai`, `📍 ${dRound}m ✕`);
        }
      }, (err) => {
        if (err && err.code === 1) {
          updateGeoStatusUi("bad", "📍 Location Blocked — Tap karke GPS Allow karein", "📍 Allow GPS");
        } else {
          updateGeoStatusUi("bad", "📍 GPS signal nahi mila — Phone Location ON karke tap karein", "📍 Retry GPS");
        }
      });
  }

  function getSafariSafePosition(onOk, onErr) {
    navigator.geolocation.getCurrentPosition(
      onOk,
      (err) => {
        if (err && err.code === 1) {
          onErr(err);
          return;
        }
        navigator.geolocation.getCurrentPosition(
          onOk,
          onErr,
          { enableHighAccuracy: false, timeout: 10000, maximumAge: 60000 }
        );
      },
      { enableHighAccuracy: true, timeout: 7000, maximumAge: 15000 }
    );
  }

  function haversineMeters(lat1, lng1, lat2, lng2) {
    const R = 6371000;
    const toRad = (d) => (d * Math.PI) / 180;
    const dLat = toRad(lat2 - lat1);
    const dLng = toRad(lng2 - lng1);
    const a =
      Math.sin(dLat / 2) * Math.sin(dLat / 2) +
      Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) *
      Math.sin(dLng / 2) * Math.sin(dLng / 2);
    return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  }

  async function verifyInsideCafeArea(actionLabel) {
    try {
      const freshGeo = window.QrApi.fetchCafeGeofence
        ? await window.QrApi.fetchCafeGeofence()
        : null;
      if (freshGeo) state.geofence = freshGeo;
    } catch {}

    const geo = state.geofence;
    if (!geo || geo.lat == null || geo.lng == null || Number.isNaN(geo.lat) || Number.isNaN(geo.lng)) {
      return true; // Cafe GPS not configured yet
    }
    const radiusM = Number(geo.radiusM || 100) || 100;

    if (!navigator.geolocation) {
      showToast("Location support nahi mila — GPS on karke Chrome/Safari use karein");
      return false;
    }

    return new Promise((resolve) => {
      getSafariSafePosition((pos) => {
          const dist = haversineMeters(
            pos.coords.latitude,
            pos.coords.longitude,
            geo.lat,
            geo.lng
          );
          const accBuffer = Math.min(Number(pos.coords.accuracy || 0), 25);
          const effectiveDist = Math.max(0, dist - accBuffer);
          if (effectiveDist <= radiusM) {
            updateGeoStatusUi("ok", `📍 Verified: Cafe ke andar (${Math.round(dist)}m / ${radiusM}m)`, `📍 ${Math.round(dist)}m ✓`);
            resolve(true);
          } else {
            updateGeoStatusUi("bad", `📍 Aap ${Math.round(dist)}m door hain — Order sirf ${radiusM}m ke andar allow hai`, `📍 ${Math.round(dist)}m ✕`);
            showToast(`📍 Aap cafe se ${Math.round(dist)}m door hain — ${actionLabel} sirf ${radiusM}m ke andar allow hai`);
            resolve(false);
          }
        }, (err) => {
          if (err && err.code === 1) {
            showToast(`📍 ${actionLabel} ke liye phone Location (GPS) Allow karein`);
          } else {
            showToast("�� GPS location detect nahi hui — Location ON karke phir try karein");
          }
          resolve(false);
        });
    });
  }

  async function sendWaiterCall(reason) {
    if (state.orderMode !== "DINE_IN" || !state.selectedTable) {
      showToast("Waiter bulane ke liye pehle apni Table select karein");
      openTableFirstGate();
      refreshLiveLocationStatus();
      return;
    }
    const now = Date.now();
    if (now - state.lastWaiterCallAt < 15000) {
      const waitSec = Math.ceil((15000 - (now - state.lastWaiterCallAt)) / 1000);
      showToast(`Waiter call bhej di gayi hai — ${waitSec}s baad dobara call karein`);
      return;
    }
    const modal = document.getElementById("waiter-call-modal");
    showToast("📍 Cafe location verify ho rahi hai...");
    const inside = await verifyInsideCafeArea("Waiter Call");
    if (!inside) return;

    try {
      await window.QrApi.submitWaiterCall({
        physical_table_id: state.selectedTable.id,
        table_name: state.selectedTable.table_name,
        reason: reason || "Call Waiter",
        device_id: state.deviceId,
        status: "PENDING"
      });
      state.lastWaiterCallAt = Date.now();
      if (modal) modal.classList.add("hidden");
      showToast(`🔔 ${state.selectedTable.table_name}: ${reason} — Waiter aa rahe hain!`);
    } catch (e) {
      showToast(`Waiter call failed: ${e.message || e}`);
    }
  }

  function getActiveDineInTableName() {
    const owners = (state.tableStatusMap && state.tableStatusMap.owners) || {};
    const myDev = String(state.deviceId || "").trim();
    if (myDev) {
      for (const [tid, devs] of Object.entries(owners)) {
        if (Array.isArray(devs) && devs.includes(myDev)) {
          const found = (state.tables || []).find((t) => String(t.id) === String(tid));
          return found ? found.table_name : `Table ${tid}`;
        }
      }
    }
    const tracked = state.liveOrders || state.myOrders || [];
    if (Array.isArray(tracked)) {
      for (const ord of tracked) {
        const st = String(ord.status || "").toUpperCase();
        const tbl = String(ord.table_name || ord.order_type || "").trim();
        const isDineIn = ord.physical_table_id != null || (tbl && !tbl.toLowerCase().startsWith("takeaway"));
        if (isDineIn && (st === "PENDING" || st === "ACCEPTED")) {
          return tbl || "Active Table";
        }
      }
    }
    return null;
  }

  function syncTakeawayLockUi() {
    const tkBtn = document.getElementById("btn-gate-takeaway");
    if (!tkBtn) return;
    const activeTable = getActiveDineInTableName();
    const subEl = tkBtn.querySelector("small");
    if (activeTable) {
      tkBtn.classList.add("locked-takeaway");
      tkBtn.dataset.lockedTable = activeTable;
      if (subEl) subEl.textContent = `🔒 ${activeTable} active hai — bill settle hone tak Takeaway band hai`;
    } else {
      tkBtn.classList.remove("locked-takeaway");
      delete tkBtn.dataset.lockedTable;
      if (subEl) subEl.textContent = "Counter se pack karwayein";
    }
  }

  async function handlePlaceOrder() {
    if (!state.cart.length) return showToast("Pehle items add karein");
    if (state.orderMode === "DINE_IN" && !state.selectedTable) {
      document.getElementById("cart-modal").classList.add("hidden");
      openTableFirstGate();
      return showToast("Pehle apna Table select karein");
    }

    // ACTIVE_TABLE_GUARD: Ek phone se ek time par sirf ek hi active Dine-In table allow karein
    if (state.orderMode === "DINE_IN" && state.selectedTable) {
      const otherActive = (state.myOrders || []).find((o) => {
        const st = String(o.status || "").toUpperCase();
        const isActive = st === "PENDING" || st === "ACCEPTED";
        const oTid = o.physical_table_id != null ? String(o.physical_table_id) : "";
        return isActive && oTid && oTid !== String(state.selectedTable.id);
      });
      if (otherActive) {
        return showToast(
          `Aapka ${otherActive.table_name || "doosri table"} par order already chal raha hai.`
        );
      }
    }

    const btn = document.getElementById("btn-place-order");
    btn.disabled = true;
    btn.textContent = "Checking Location...";
    if (state.orderMode === "TAKEAWAY") {
      try {
        if (window.QrApi && window.QrApi.fetchTableStatuses) {
          state.tableStatusMap = await window.QrApi.fetchTableStatuses();
        }
      } catch {}
      const activeTbl = getActiveDineInTableName();
      if (activeTbl) {
        syncTakeawayLockUi();
        showToast(`🔒 Aapka ${activeTbl} active hai — Takeaway order nahi dal sakte`);
        btn.disabled = false;
        btn.textContent = "Send Order to Counter";
        return;
      }
    }
        const insideCafe = await verifyInsideCafeArea("Order");
    if (!insideCafe) {
      btn.disabled = false;
      btn.textContent = "Send Order to Counter";
      return;
    }
    btn.textContent = "Sending Order...";

    const custName = document.getElementById("cust-name").value.trim();
    const custPhone = document.getElementById("cust-phone").value.trim();
    const custNote = document.getElementById("cust-note").value.trim();
    const { total } = window.QrCart.calcTotals(state.cart);

    const isTakeaway = state.orderMode === "TAKEAWAY";
    const orderType = isTakeaway
      ? custName ? `Takeaway - ${custName}` : "Takeaway"
      : state.selectedTable.table_name;

    const itemsDetail = state.cart.map((c) => {
      const addonNote = c.addons.map((a) => `+${a.name} (+₹${a.price})`).join(" • ");
      const fullNote = [c.note, addonNote].filter(Boolean).join(" • ");
      return {
        item_name: c.item.item_name,
        price: c.unitPrice,
        qty: c.qty,
        kitchen_name: c.item.kitchen_name || "General",
        is_parcel: isTakeaway,
        note: fullNote
      };
    });

    try {
      const created = await window.QrApi.submitQrOrder({
        physical_table_id: isTakeaway ? null : state.selectedTable.id,
        table_name: isTakeaway ? "Takeaway" : state.selectedTable.table_name,
        zone_name: isTakeaway ? "Takeaway" : state.selectedTable.zone_name,
        order_type: orderType,
        customer_name: custName,
        customer_phone: custPhone,
        customer_note: custNote,
        items_detail: itemsDetail,
        total_amount: total,
        status: "PENDING",
        device_id: state.deviceId,
        device_info: state.deviceInfo
      });

      window.QrTracker.saveOrderId(created.id);
      state.cart = [];
      document.getElementById("cust-note").value = "";
      document.getElementById("cart-modal").classList.add("hidden");
      refreshUI();
      await refreshTrackerOrders();
      document.getElementById("tracker-modal").classList.remove("hidden");
      showToast("Order Counter par bhej diya gaya!");
    } catch (e) {
      showToast(`Order failed: ${e.message || e}`);
    } finally {
      btn.disabled = false;
      btn.textContent = "Send Order to Counter";
    }
  }

  async function boot() {
    try {
      window.QrApi.init();
      state.deviceId = window.QrTracker.getDeviceId();
      state.deviceInfo = window.QrTracker.detectDeviceInfo();
      state.isScanUnlocked = checkAndConsumeScanToken();

      // Always subscribe & detect this mobile's live orders + Kitchen KDS updates
      window.QrApi.subscribeQrOrders(
        (updated) => {
          const ids = window.QrTracker.loadSavedIds().map(String);
          if (updated.device_id === state.deviceId || ids.includes(String(updated.id))) {
            refreshTrackerOrders();
            const st = String(updated.status || "").toUpperCase();
            if (st !== "SETTLED") {
              showToast(`Order #${updated.id}: ${st}`);
            }
          }
        },
        (updatedPos) => {
          const posId = String(updatedPos.id || "");
          if (state.myOrders.some((o) => String(o.pos_order_id || "") === posId)) {
            refreshTrackerOrders();
          }
        }
      );
      setInterval(() => refreshTrackerOrders(), 5000);

      // CASE A: Opened directly without scanning QR -> Lock ordering, still show mobile's live order status!
      if (!state.isScanUnlocked) {
        const shopName = await window.QrApi.fetchShopNameOnly();
        state.shopName = shopName;
        document.title = `${shopName} • Scan QR to Order`;
        document.getElementById("lock-shop-name").textContent = shopName;
        document.getElementById("lock-device-pill").textContent =
          `Mobile Detected: ${state.deviceInfo} • ${state.deviceId}`;
        document.getElementById("scan-lock-screen").classList.remove("hidden");
        await refreshTrackerOrders();
        return;
      }

      // CASE B: Scanned via QR -> Load live menu & show Table Selection FIRST
      const data = await window.QrApi.fetchInitialData();
      Object.assign(state, data);
      document.getElementById("header-shop-name").textContent = state.shopName;
      document.title = `${state.shopName} • Order Menu`;
      document.getElementById("loading-state").classList.add("hidden");

      await Promise.all([refreshTrackerOrders({ isFreshScanBoot: true }), refreshTableStatuses()]);
      window.QrApi.subscribeTableStatuses(() => refreshTableStatuses());
      setInterval(() => {
        if (!document.getElementById("table-first-screen").classList.contains("hidden")) {
          refreshTableStatuses();
        }
      }, 10000);
      openTableFirstGate();
    } catch (e) {
      document.getElementById("main-app").classList.remove("hidden");
      document.getElementById("loading-state").classList.add("hidden");
      const err = document.getElementById("error-state");
      err.textContent = `Could not load menu: ${e.message || e}`;
      err.classList.remove("hidden");
    }
  }

  // Event bindings
  document.getElementById("search-input").oninput = (e) => {
    state.searchQuery = e.target.value;
    refreshUI();
  };
  document.getElementById("btn-gate-takeaway").onclick = () => {
    state.orderMode = "TAKEAWAY";
    state.selectedTable = null;
    state.cart = []; // clear on mode switch
    enterMenuView();
    showToast("Takeaway mode selected");
  };
  document.getElementById("btn-gate-orders").onclick = async () => {
    await refreshTrackerOrders();
    document.getElementById("tracker-modal").classList.remove("hidden");
  };
  (document.getElementById("btn-lock-refresh") || {}).onclick = async () => {
    await refreshTrackerOrders();
    showToast("Order status updated");
  };
  (document.getElementById("btn-table-pill") || {}).onclick = () => openTableFirstGate();
  document.getElementById("btn-change-table").onclick = () => {
    document.getElementById("cart-modal").classList.add("hidden");
    openTableFirstGate();
  };
  document.getElementById("btn-open-cart").onclick = () => {
    document.getElementById("cart-modal").classList.remove("hidden");
    window.QrCart.renderCheckoutSheet(state, cartHandlers);
  };
  document.getElementById("btn-close-cart").onclick = () =>
    document.getElementById("cart-modal").classList.add("hidden");
  document.getElementById("btn-close-addon").onclick = () =>
    document.getElementById("addon-modal").classList.add("hidden");
  document.getElementById("btn-tracker-pill").onclick = async () => {
    await refreshTrackerOrders();
    document.getElementById("tracker-modal").classList.remove("hidden");
  };
  document.getElementById("btn-close-tracker").onclick = () =>
    document.getElementById("tracker-modal").classList.add("hidden");
  (document.getElementById("btn-order-more") || {}).onclick = () =>
    document.getElementById("tracker-modal").classList.add("hidden");
  document.getElementById("btn-place-order").onclick = handlePlaceOrder;

  (document.getElementById("btn-call-waiter") || {}).onclick = () => {
    if (state.orderMode !== "DINE_IN" || !state.selectedTable) {
      showToast("Waiter bulane ke liye pehle Table select karein");
      return;
    }
    const lbl = document.getElementById("waiter-call-table-label");
    if (lbl) lbl.textContent = `${state.selectedTable.table_name} • Staff ko turant alert jayega`;
    const m = document.getElementById("waiter-call-modal");
    if (m) m.classList.remove("hidden");
  };
  (document.getElementById("btn-close-waiter-call") || {}).onclick = () => {
    const m = document.getElementById("waiter-call-modal");
    if (m) m.classList.add("hidden");
  };
  const wcModal = document.getElementById("waiter-call-modal");
  if (wcModal) {
    wcModal.addEventListener("click", (ev) => {
      if (ev.target === wcModal) wcModal.classList.add("hidden");
    });
    wcModal.querySelectorAll("[data-wreason]").forEach((b) => {
      b.onclick = () => sendWaiterCall(b.dataset.wreason);
    });
  }
  (document.getElementById("gate-geo-bar") || {}).onclick = () => refreshLiveLocationStatus();
  (document.getElementById("menu-geo-pill") || {}).onclick = () => refreshLiveLocationStatus();
  const tkGateBtn = document.getElementById("btn-gate-takeaway");
  if (tkGateBtn) {
    tkGateBtn.addEventListener("click", (ev) => {
      syncTakeawayLockUi();
      const activeTbl = getActiveDineInTableName();
      if (activeTbl) {
        ev.preventDefault();
        ev.stopImmediatePropagation();
        showToast(`🔒 Aapka ${activeTbl} active hai — pehle table bill settle karein`);
      }
    }, true);
  }
  setInterval(syncTakeawayLockUi, 2000);
  boot();
})();
