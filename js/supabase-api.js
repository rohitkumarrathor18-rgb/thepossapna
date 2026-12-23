window.QrApi = (() => {
  let client = null;

  function init() {
    const cfg = window.QR_CONFIG || {};
    if (!cfg.SUPABASE_URL || cfg.SUPABASE_URL.includes("YOUR_SUPABASE")) {
      throw new Error("Please configure SUPABASE_URL & SUPABASE_ANON_KEY in qr_menu/config.js");
    }
    client = window.supabase.createClient(cfg.SUPABASE_URL, cfg.SUPABASE_ANON_KEY);
    return client;
  }

  function isAddonCategory(rawCat) {
    const norm = String(rawCat || "").toLowerCase().replace(/[\s\-_]+/g, "");
    return norm === "addon" || norm === "addons" || norm.includes("addon");
  }

  async function fetchShopNameOnly() {
    try {
      const { data } = await client.from("shop_settings").select("*").limit(1);
      const shop = (data && data[0]) || {};
      return shop.shop_name || shop.name || window.QR_CONFIG.DEFAULT_SHOP_NAME;
    } catch {
      return window.QR_CONFIG.DEFAULT_SHOP_NAME;
    }
  }

  async function fetchInitialData() {
    const [settingsRes, zonesRes, tablesRes, menuRes, addonsRes] = await Promise.all([
      client.from("shop_settings").select("*").limit(1),
      client.from("zones").select("*").order("id", { ascending: true }),
      client.from("tables").select("*").order("id", { ascending: true }),
      client.from("menu_item").select("*").order("item_name", { ascending: true }),
      client.from("category_addons").select("*")
    ]);

    if (menuRes.error) throw menuRes.error;
    if (tablesRes.error) throw tablesRes.error;

    const shop = (settingsRes.data && settingsRes.data[0]) || {};
    const shopName = shop.shop_name || shop.name || window.QR_CONFIG.DEFAULT_SHOP_NAME;
    const geofence = {
      lat: shop.cafe_lat != null && shop.cafe_lat !== "" ? Number(shop.cafe_lat) : null,
      lng: shop.cafe_lng != null && shop.cafe_lng !== "" ? Number(shop.cafe_lng) : null,
      radiusM: Number(shop.geofence_radius_m || 100) || 100
    };

    const zones = (zonesRes.data || []).map((z) => ({
      id: z.id,
      zone_name: String(z.zone_name || "Main Hall").trim()
    }));

    const tables = (tablesRes.data || []).map((t) => ({
      id: t.id,
      table_name: String(t.table_name || `Table ${t.id}`).trim(),
      zone_name: String(t.zone_name || (zones[0]?.zone_name || "Main Hall")).trim()
    }));

    const menuItems = [];
    const globalAddonMap = {};

    for (const m of menuRes.data || []) {
      if (m.is_available === false) continue;
      const itemName = String(m.item_name || m.name || "Item").trim();
      const price = Number(m.price ?? m.item_price ?? m.rate ?? 0);
      const category = String(m.category || m.category_name || "Menu").trim();
      const kitchenName = String(m.kitchen_name || "General").trim();

      if (isAddonCategory(category)) {
        if (itemName) {
          globalAddonMap[itemName.toLowerCase()] = { name: itemName, price };
        }
      } else {
        menuItems.push({
          id: m.id,
          item_name: itemName,
          price,
          category,
          kitchen_name: kitchenName,
          allow_addons: m.allow_addons === true
        });
      }
    }

    const addonsByCat = {};
    for (const a of addonsRes.data || []) {
      const cat = String(a.category || a.category_name || "").trim().toLowerCase();
      const name = String(a.addon_name || a.name || a.title || "").trim();
      const price = Number(a.price ?? a.addon_price ?? a.extra_price ?? 0);
      if (!name) continue;
      if (cat) {
        if (!addonsByCat[cat]) addonsByCat[cat] = [];
        addonsByCat[cat].push({ name, price });
      }
      if (!globalAddonMap[name.toLowerCase()]) {
        globalAddonMap[name.toLowerCase()] = { name, price };
      }
    }

    const globalAddons = Object.values(globalAddonMap).sort((a, b) =>
      a.name.toLowerCase().localeCompare(b.name.toLowerCase())
    );

    return { shopName, geofence, zones, tables, menuItems, addonsByCat, globalAddons };
  }

  async function submitWaiterCall(payload) {
    const { data, error } = await client
      .from("waiter_calls")
      .insert(payload)
      .select()
      .single();
    if (error) throw error;
    return data;
  }

  async function fetchCafeGeofence() {
    try {
      const { data } = await client
        .from("shop_settings")
        .select("cafe_lat, cafe_lng, geofence_radius_m")
        .limit(1);
      const shop = (data && data[0]) || {};
      return {
        lat: shop.cafe_lat != null && shop.cafe_lat !== "" ? Number(shop.cafe_lat) : null,
        lng: shop.cafe_lng != null && shop.cafe_lng !== "" ? Number(shop.cafe_lng) : null,
        radiusM: Number(shop.geofence_radius_m || 100) || 100
      };
    } catch {
      return null;
    }
  }

  async function submitQrOrder(payload) {
    const { data, error } = await client
      .from("qr_orders")
      .insert(payload)
      .select()
      .single();
    if (error) throw error;
    return data;
  }

  async function fetchDeviceOrders(deviceId, fallbackIds = []) {
    const sinceIso = new Date(Date.now() - 12 * 60 * 60 * 1000).toISOString();
    let rows = [];

    if (deviceId) {
      const { data, error } = await client
        .from("qr_orders")
        .select("*")
        .eq("device_id", deviceId)
        .gte("created_at", sinceIso)
        .order("created_at", { ascending: false })
        .limit(15);
      if (!error && data) rows = data;
    }

    if (fallbackIds.length) {
      const existingIds = new Set(rows.map((r) => String(r.id)));
      const missing = fallbackIds.filter((id) => !existingIds.has(String(id)));
      if (missing.length) {
        const { data } = await client
          .from("qr_orders")
          .select("*")
          .in("id", missing)
          .order("created_at", { ascending: false });
        if (data) rows = [...rows, ...data];
      }
    }

    rows.sort((a, b) => new Date(b.created_at) - new Date(a.created_at));

    const posIds = rows
      .filter((r) => r.status === "ACCEPTED" && r.pos_order_id)
      .map((r) => r.pos_order_id);

    if (posIds.length) {
      try {
        const { data: posRows } = await client
          .from("orders")
          .select("id, status, items_detail")
          .in("id", posIds);
        const byId = {};
        for (const p of posRows || []) byId[String(p.id)] = p;
        for (const r of rows) {
          const p = byId[String(r.pos_order_id)];
          if (p) {
            const pItems = Array.isArray(p.items_detail) ? p.items_detail : [];
            const active = pItems.filter((it) => it.status !== "CANCELLED");
            const ordSt = String(p.status || "").toUpperCase();
            const itemSts = active.map((it) => String(it.status || "").toUpperCase());
            if ((itemSts.length && itemSts.every((s) => s === "SERVED")) || ordSt === "SERVED") {
              r._live_stage = "SERVED";
            } else if ((itemSts.length && itemSts.every((s) => s === "READY" || s === "SERVED")) || ordSt === "READY") {
              r._live_stage = "READY";
            } else if (
              itemSts.some((s) => s === "PREPARING" || s === "COOKING" || s === "IN_PROGRESS") ||
              ordSt === "PREPARING" ||
              ordSt === "COOKING"
            ) {
              r._live_stage = "PREPARING";
            } else {
              r._live_stage = "QUEUE";
            }
          }
        }
      } catch {}
    }

    return rows;
  }

  function subscribeQrOrders(onUpdate, onPosOrderUpdate) {
    const ch = client
      .channel("qr_orders_live_customer")
      .on(
        "postgres_changes",
        { event: "UPDATE", schema: "public", table: "qr_orders" },
        (payload) => onUpdate(payload.new)
      );
    if (typeof onPosOrderUpdate === "function") {
      ch.on(
        "postgres_changes",
        { event: "UPDATE", schema: "public", table: "orders" },
        (payload) => onPosOrderUpdate(payload.new)
      );
    }
    return ch.subscribe();
  }

  async function fetchTableStatuses() {
    const running = {};
    const pending = {};
    const owners = {};
    const openSessionIds = new Set();
    const activeOrderSessionIds = new Set();

    try {
      const [sessRes, ordersRes, activeQrRes] = await Promise.all([
        client
          .from("table_sessions")
          .select("id, physical_table_id, status")
          .eq("status", "OPEN"),
        client
          .from("orders")
          .select("id, session_id, status, items_detail")
          .neq("status", "COMPLETED")
          .neq("status", "CANCELLED"),
        client
          .from("qr_orders")
          .select("physical_table_id, status, device_id, pos_session_id")
          .in("status", ["PENDING", "ACCEPTED"])
      ]);

      const hasOrdersData = !ordersRes.error && Array.isArray(ordersRes.data);
      if (hasOrdersData) {
        for (const ord of ordersRes.data) {
          const st = String(ord.status || "").toUpperCase();
          if (st === "COMPLETED" || st === "CANCELLED" || st === "PAID") continue;
          const items = Array.isArray(ord.items_detail) ? ord.items_detail : [];
          const hasLiveItem = items.some((it) => {
            if (!it || typeof it !== "object") return false;
            return String(it.status || "").toUpperCase() !== "CANCELLED";
          });
          if (!hasLiveItem) continue;
          if (ord.session_id != null && String(ord.session_id).trim() !== "") {
            activeOrderSessionIds.add(String(ord.session_id));
          }
        }
      }

      if (!sessRes.error && Array.isArray(sessRes.data)) {
        for (const row of sessRes.data) {
          const sid = row.id != null ? String(row.id) : "";
          if (hasOrdersData && (!sid || !activeOrderSessionIds.has(sid))) {
            continue;
          }
          if (sid) openSessionIds.add(sid);
          if (row.physical_table_id != null) {
            const key = String(row.physical_table_id);
            running[key] = (running[key] || 0) + 1;
          }
        }
      }

      if (!activeQrRes.error && Array.isArray(activeQrRes.data)) {
        for (const row of activeQrRes.data) {
          if (row.physical_table_id == null) continue;
          const key = String(row.physical_table_id);
          const st = String(row.status || "").toUpperCase();
          const dev = String(row.device_id || "").trim();

          if (st === "PENDING") {
            pending[key] = (pending[key] || 0) + 1;
            if (dev) {
              if (!owners[key]) owners[key] = [];
              if (!owners[key].includes(dev)) owners[key].push(dev);
            }
          } else if (st === "ACCEPTED") {
            const sessId = row.pos_session_id != null ? String(row.pos_session_id) : "";
            const matchesOpenSession =
              (sessId && openSessionIds.has(sessId)) ||
              (!sessId && Boolean(running[key]));
            if (matchesOpenSession && dev) {
              if (!owners[key]) owners[key] = [];
              if (!owners[key].includes(dev)) owners[key].push(dev);
            }
          }
        }
      }
    } catch (e) {
      console.warn("Table status fetch skipped:", e);
    }

    return { running, pending, owners };
  }

  function subscribeTableStatuses(onChange) {
    return client
      .channel("qr_table_status_live")
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "table_sessions" },
        () => onChange()
      )
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "orders" },
        () => onChange()
      )
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "qr_orders" },
        () => onChange()
      )
      .subscribe();
  }

  return { init, fetchShopNameOnly, fetchInitialData, submitQrOrder, submitWaiterCall, fetchCafeGeofence, fetchDeviceOrders, subscribeQrOrders, fetchTableStatuses, subscribeTableStatuses };
})();
