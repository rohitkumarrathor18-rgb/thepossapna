window.QrTracker = (() => {
  const ORDER_IDS_KEY = "sapna_qr_order_ids_v1";
  const DEVICE_ID_KEY = "sapna_mobile_device_id_v1";
  const DISMISSED_REJECTED_KEY = "sapna_dismissed_rejected_ids_v1";
  const SETTLED_ACK_KEY = "sapna_settled_ack_ids_v1";

  function readIdList(key, limit = 50) {
    try {
      const raw = JSON.parse(localStorage.getItem(key) || "[]");
      return Array.isArray(raw) ? raw.map(String).slice(0, limit) : [];
    } catch {
      return [];
    }
  }

  function writeIdList(key, ids, limit = 50) {
    try {
      const unique = Array.from(new Set(ids.map(String))).slice(0, limit);
      localStorage.setItem(key, JSON.stringify(unique));
    } catch {}
  }

  function getDeviceId() {
    let id = "";
    try {
      id = localStorage.getItem(DEVICE_ID_KEY) || "";
      if (!id) {
        const rand = (window.crypto && crypto.randomUUID)
          ? crypto.randomUUID().slice(0, 12).toUpperCase()
          : `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 8)}`.toUpperCase();
        id = `MOB-${rand}`;
        localStorage.setItem(DEVICE_ID_KEY, id);
      }
    } catch {
      id = `MOB-TEMP-${Date.now()}`;
    }
    return id;
  }

  function detectDeviceInfo() {
    const ua = navigator.userAgent || "";
    let os = "Device";
    if (/Android/i.test(ua)) os = "Android Mobile";
    else if (/iPhone/i.test(ua)) os = "iPhone";
    else if (/iPad/i.test(ua)) os = "iPad";
    else if (/Mac/i.test(ua)) os = "Mac";
    else if (/Windows/i.test(ua)) os = "Windows";

    let browser = "Browser";
    if (/Edg/i.test(ua)) browser = "Edge";
    else if (/Chrome/i.test(ua)) browser = "Chrome";
    else if (/Safari/i.test(ua)) browser = "Safari";
    else if (/Firefox/i.test(ua)) browser = "Firefox";
    return `${os} (${browser})`;
  }

  function loadSavedIds() {
    return readIdList(ORDER_IDS_KEY, 15);
  }

  function saveOrderId(id) {
    const ids = loadSavedIds().filter((x) => x !== String(id));
    ids.unshift(String(id));
    writeIdList(ORDER_IDS_KEY, ids, 15);
  }

  function clearSavedOrderIds() {
    try {
      localStorage.removeItem(ORDER_IDS_KEY);
    } catch {}
  }

  function getDismissedRejectedIds() {
    return new Set(readIdList(DISMISSED_REJECTED_KEY, 60));
  }

  function dismissRejectedIds(ids) {
    if (!ids || !ids.length) return;
    const prev = readIdList(DISMISSED_REJECTED_KEY, 60);
    writeIdList(DISMISSED_REJECTED_KEY, [...ids.map(String), ...prev], 60);
  }

  function getSettledAckIds() {
    return new Set(readIdList(SETTLED_ACK_KEY, 60));
  }

  function ackSettledIds(ids) {
    if (!ids || !ids.length) return;
    const prev = readIdList(SETTLED_ACK_KEY, 60);
    writeIdList(SETTLED_ACK_KEY, [...ids.map(String), ...prev], 60);
  }

  function getDisplayStage(order) {
    const st = String(order.status || "").toUpperCase();
    if (st === "SETTLED") {
      return { code: "SETTLED", badge: "Bill Settled", text: "Bill Settled • Thank you for visiting!" };
    }
    if (st === "REJECTED") {
      return { code: "REJECTED", badge: "Rejected", text: "Order Declined by Counter (Dobara QR scan par hat jayega)" };
    }
    if (st === "PENDING") {
      return { code: "PENDING", badge: "Pending", text: "Waiting for Counter Approval" };
    }
    const stage = String(order._live_stage || "QUEUE").toUpperCase();
    if (stage === "SERVED") {
      return { code: "SERVED", badge: "Served", text: "Served • Enjoy your meal!" };
    }
    if (stage === "READY") {
      return { code: "READY", badge: "Ready for Serve", text: "Ready for Serve • Bringing to your table" };
    }
    if (stage === "PREPARING" || stage === "COOKING" || stage === "IN_PROGRESS") {
      return { code: "PREPARING", badge: "Preparing", text: "Preparing • Kitchen mein ban raha hai" };
    }
    return { code: "QUEUE", badge: "Pending • Kitchen is Full", text: "Confirmed • Kitchen is Full (Order in Queue)" };
  }

  function buildCardsHtml(orders) {
    return orders
      .map((o) => {
        const items = Array.isArray(o.items_detail) ? o.items_detail : [];
        const lines = items
          .map((it) => `${it.qty}× ${window.QrMenu.escapeHtml(it.item_name)} (₹${it.price * it.qty})`)
          .join("<br/>");
        const timeStr = o.created_at
          ? new Date(o.created_at).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })
          : "";
        const st = getDisplayStage(o);
        return `
          <div class="tracker-card">
            <div class="tracker-top">
              <strong>#${o.id} • ${window.QrMenu.escapeHtml(o.order_type || o.table_name)}</strong>
              <span class="status-badge status-${st.code}">${window.QrMenu.escapeHtml(st.badge)}</span>
            </div>
            <div class="muted" style="margin-bottom:8px;">${window.QrMenu.escapeHtml(st.text)}${timeStr ? ` • ${timeStr}` : ""}</div>
            ${o.reject_reason ? `<div style="color:#DC2626;font-size:12px;margin-bottom:6px;">Reason: ${window.QrMenu.escapeHtml(o.reject_reason)}</div>` : ""}
            <div style="font-size:13px;line-height:1.5;">${lines}</div>
            <div style="margin-top:8px;font-weight:800;color:#2C432D;">Total: ₹${o.total_amount}</div>
          </div>`;
      })
      .join("");
  }

  function renderAllTrackers(orders) {
    const pill = document.getElementById("btn-tracker-pill");
    const countEl = document.getElementById("tracker-count");
    const modalList = document.getElementById("tracker-list");

    const gateBtn = document.getElementById("btn-gate-orders");
    const gateCount = document.getElementById("gate-order-count");

    const lockWrap = document.getElementById("lock-orders-section");
    const lockList = document.getElementById("lock-orders-list");

    if (!orders.length) {
      pill.classList.add("hidden");
      gateBtn.classList.add("hidden");
      lockWrap.classList.add("hidden");
      modalList.innerHTML = `<div class="muted">Is mobile se abhi koi active order nahi mila.</div>`;
      return;
    }

    const cardsHtml = buildCardsHtml(orders);
    pill.classList.remove("hidden");
    countEl.textContent = String(orders.length);
    modalList.innerHTML = cardsHtml;

    gateBtn.classList.remove("hidden");
    gateCount.textContent = String(orders.length);

    lockWrap.classList.remove("hidden");
    lockList.innerHTML = cardsHtml;
  }

  return {
    getDeviceId,
    detectDeviceInfo,
    loadSavedIds,
    saveOrderId,
    clearSavedOrderIds,
    getDismissedRejectedIds,
    dismissRejectedIds,
    getSettledAckIds,
    ackSettledIds,
    getDisplayStage,
    renderAllTrackers
  };
})();
