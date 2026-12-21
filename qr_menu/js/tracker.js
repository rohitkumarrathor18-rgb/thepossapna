window.QrTracker = (() => {
  const ORDER_IDS_KEY = "sapna_qr_order_ids_v1";
  const DEVICE_ID_KEY = "sapna_mobile_device_id_v1";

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
    try {
      const raw = JSON.parse(localStorage.getItem(ORDER_IDS_KEY) || "[]");
      return Array.isArray(raw) ? raw.slice(0, 15) : [];
    } catch {
      return [];
    }
  }

  function saveOrderId(id) {
    const ids = loadSavedIds().filter((x) => String(x) !== String(id));
    ids.unshift(id);
    try {
      localStorage.setItem(ORDER_IDS_KEY, JSON.stringify(ids.slice(0, 15)));
    } catch {}
  }

  function getDisplayStage(order) {
    if (order.status === "REJECTED") return { code: "REJECTED", text: "Declined by Counter" };
    if (order.status === "PENDING") return { code: "PENDING", text: "Waiting for Counter Approval" };
    const stage = String(order._live_stage || "").toUpperCase();
    if (stage === "SERVED") return { code: "SERVED", text: "Order Served • Enjoy your meal!" };
    if (stage === "READY") return { code: "READY", text: "Order Ready! Serving shortly" };
    if (stage === "PREPARING" || stage === "COOKING") return { code: "PREPARING", text: "Kitchen mein ban raha hai" };
    return { code: "ACCEPTED", text: "Confirmed • Sent to Kitchen" };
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
              <span class="status-badge status-${st.code}">${window.QrMenu.escapeHtml(st.code)}</span>
            </div>
            <div class="muted" style="margin-bottom:8px;">${st.text}${timeStr ? ` • ${timeStr}` : ""}</div>
            ${o.reject_reason ? `<div style="color:#DC2626;font-size:12px;margin-bottom:6px;">Reason: ${window.QrMenu.escapeHtml(o.reject_reason)}</div>` : ""}
            <div style="font-size:13px;line-height:1.5;">${lines}</div>
            <div style="margin-top:8px;font-weight:800;color:#2C432D;">Total: ₹${o.total_amount}</div>
          </div>`;
      })
      .join("");
  }

  function renderAllTrackers(orders) {
    // 1. Main menu header pill & modal
    const pill = document.getElementById("btn-tracker-pill");
    const countEl = document.getElementById("tracker-count");
    const modalList = document.getElementById("tracker-list");

    // 2. Table-first gate button
    const gateBtn = document.getElementById("btn-gate-orders");
    const gateCount = document.getElementById("gate-order-count");

    // 3. Lock screen live status block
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

  return { getDeviceId, detectDeviceInfo, loadSavedIds, saveOrderId, renderAllTrackers };
})();
