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
    tableStatusMap: { running: {}, pending: {} }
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
    const pill = document.getElementById("btn-table-pill");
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
    document.getElementById("main-app").classList.add("hidden");
    document.getElementById("table-first-screen").classList.remove("hidden");
    document.getElementById("table-gate-shop").textContent = state.shopName;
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
          const live = String(o._live_stage || "").toUpperCase();
          return o.physical_table_id != null && st !== "REJECTED" && live !== "SERVED";
        })
        .map((o) => String(o.physical_table_id))
    );

    const runningMap = (state.tableStatusMap && state.tableStatusMap.running) || {};
    const pendingMap = (state.tableStatusMap && state.tableStatusMap.pending) || {};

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
        const isMine = myActiveTableIds.has(tid);
        const isRunning = Boolean(runningMap[tid]);
        const isPending = Boolean(pendingMap[tid]);

        let statusClass = "is-free";
        let dotClass = "dot-free";
        let statusLabel = "Free";

        if (isMine) {
          statusClass = "is-mine";
          dotClass = "dot-mine";
          statusLabel = isPending ? "Your Order" : "Your Table";
        } else if (isRunning) {
          statusClass = "is-running";
          dotClass = "dot-running";
          statusLabel = "Running";
        } else if (isPending) {
          statusClass = "is-pending";
          dotClass = "dot-pending";
          statusLabel = "QR Pending";
        }

        return `
          <button class="table-btn ${statusClass} ${isSel ? "selected" : ""}" data-gtid="${t.id}" type="button">
            <span class="tbl-name">${window.QrMenu.escapeHtml(t.table_name)}</span>
            <span class="tbl-status"><i class="tbl-dot ${dotClass}"></i>${statusLabel}</span>
          </button>`;
      })
      .join("");

    grid.querySelectorAll("[data-gtid]").forEach((b) => {
      b.onclick = () => {
        const tbl = state.tables.find((t) => String(t.id) === b.dataset.gtid);
        if (!tbl) return;
        const tid = String(tbl.id);
        const isRunning = Boolean(runningMap[tid]);
        state.orderMode = "DINE_IN";
        state.selectedTable = tbl;
        enterMenuView();
        showToast(isRunning ? `${tbl.table_name} selected (Running)` : `${tbl.table_name} selected`);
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

  async function refreshTrackerOrders() {
    try {
      const savedIds = window.QrTracker.loadSavedIds();
      state.myOrders = await window.QrApi.fetchDeviceOrders(state.deviceId, savedIds);
      window.QrTracker.renderAllTrackers(state.myOrders);
    } catch (e) {
      console.warn("Tracker sync error:", e);
    }
  }

  async function handlePlaceOrder() {
    if (!state.cart.length) return showToast("Pehle items add karein");
    if (state.orderMode === "DINE_IN" && !state.selectedTable) {
      document.getElementById("cart-modal").classList.add("hidden");
      openTableFirstGate();
      return showToast("Pehle apna Table select karein");
    }

    const btn = document.getElementById("btn-place-order");
    btn.disabled = true;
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

      // Always subscribe & detect this mobile's live orders
      window.QrApi.subscribeQrOrders((updated) => {
        const ids = window.QrTracker.loadSavedIds().map(String);
        if (updated.device_id === state.deviceId || ids.includes(String(updated.id))) {
          refreshTrackerOrders();
          showToast(`Order #${updated.id}: ${updated.status}`);
        }
      });
      setInterval(refreshTrackerOrders, 8000);

      // CASE A: Opened directly without scanning QR -> Lock ordering, still show mobile's live order status!
      if (!state.isScanUnlocked) {
        const shopName = await window.QrApi.fetchShopNameOnly();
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
      document.getElementById("shop-name").textContent = state.shopName;
      document.title = `${state.shopName} • Order Menu`;
      document.getElementById("loading-state").classList.add("hidden");

      await Promise.all([refreshTrackerOrders(), refreshTableStatuses()]);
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
    enterMenuView();
    showToast("Takeaway mode selected");
  };
  document.getElementById("btn-gate-orders").onclick = async () => {
    await refreshTrackerOrders();
    document.getElementById("tracker-modal").classList.remove("hidden");
  };
  document.getElementById("btn-lock-refresh").onclick = async () => {
    await refreshTrackerOrders();
    showToast("Order status updated");
  };
  document.getElementById("btn-table-pill").onclick = () => openTableFirstGate();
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
  document.getElementById("btn-order-more").onclick = () =>
    document.getElementById("tracker-modal").classList.add("hidden");
  document.getElementById("btn-place-order").onclick = handlePlaceOrder;

  boot();
})();
