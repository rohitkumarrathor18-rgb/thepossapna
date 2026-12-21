window.QrMenu = (() => {
  let pendingItem = null;

  function isDosaItem(item) {
    const cat = String(item.category || "").toLowerCase();
    const name = String(item.item_name || "").toLowerCase();
    return cat.includes("dosa") || name.includes("dosa");
  }

  function getAddonsForItem(state, item) {
    const merged = {};
    const catKey = String(item.category || "").toLowerCase();
    if (isDosaItem(item)) {
      const catList = state.addonsByCat[catKey] || [];
      const dosaKey = Object.keys(state.addonsByCat || {}).find((k) => k.includes("dosa"));
      const dosaList = dosaKey ? state.addonsByCat[dosaKey] : [];
      for (const a of [...catList, ...dosaList]) {
        merged[a.name.toLowerCase()] = a;
      }
    }
    for (const a of state.globalAddons || []) {
      if (!merged[a.name.toLowerCase()]) {
        merged[a.name.toLowerCase()] = a;
      }
    }
    return Object.values(merged).sort((a, b) =>
      a.name.toLowerCase().localeCompare(b.name.toLowerCase())
    );
  }

  function renderCategories(state, onSelect) {
    const el = document.getElementById("category-tabs");
    const cats = ["All", ...Array.from(new Set(state.menuItems.map((i) => i.category)))];
    el.innerHTML = cats
      .map(
        (c) => `<button class="cat-chip ${state.activeCategory === c ? "active" : ""}" data-cat="${escapeHtml(c)}">${escapeHtml(c)}</button>`
      )
      .join("");
    el.querySelectorAll(".cat-chip").forEach((btn) => {
      btn.onclick = () => onSelect(btn.dataset.cat);
    });
  }

  function renderMenu(state, handlers) {
    const el = document.getElementById("menu-list");
    const q = state.searchQuery.trim().toLowerCase();
    const filtered = state.menuItems.filter((item) => {
      const catOk = state.activeCategory === "All" || item.category === state.activeCategory;
      const qOk = !q || item.item_name.toLowerCase().includes(q) || item.category.toLowerCase().includes(q);
      return catOk && qOk;
    });

    if (!filtered.length) {
      el.innerHTML = `<div class="state-box">No items found matching your search.</div>`;
      return;
    }

    el.innerHTML = filtered
      .map((item) => {
        const availableAddons = item.allow_addons === true ? getAddonsForItem(state, item) : [];
        const autoPopupDosa = item.allow_addons === true && isDosaItem(item) && availableAddons.length > 0;
        const totalQty = state.cart
          .filter((c) => c.item.id === item.id)
          .reduce((sum, c) => sum + c.qty, 0);

        const primaryAction =
          totalQty > 0 && !autoPopupDosa
            ? `<div class="qty-box">
                 <button data-dec="${item.id}" type="button">−</button>
                 <span>${totalQty}</span>
                 <button data-inc="${item.id}" type="button">+</button>
               </div>`
            : `<button class="btn-add" data-add="${item.id}" type="button">
                 ${totalQty > 0 ? `+ Add (${totalQty})` : "+ Add"}
               </button>`;

        const addonBtn =
          availableAddons.length > 0 && !autoPopupDosa
            ? `<button class="btn-addon-chip" data-open-addon="${item.id}" type="button">+ Add-on</button>`
            : "";

        return `
          <div class="item-card">
            <div class="item-info">
              <div class="item-cat">${escapeHtml(item.category)}</div>
              <div class="item-name">${escapeHtml(item.item_name)}</div>
              <div class="item-price">₹${item.price}</div>
              ${autoPopupDosa ? `<div class="item-addons-hint">Tap + Add for Dosa add-ons</div>` : ""}
            </div>
            <div class="item-actions-col">
              ${primaryAction}
              ${addonBtn}
            </div>
          </div>`;
      })
      .join("");

    el.querySelectorAll("[data-add]").forEach((b) => {
      b.onclick = () => {
        const item = state.menuItems.find((i) => String(i.id) === b.dataset.add);
        if (!item) return;
        const availableAddons = item.allow_addons === true ? getAddonsForItem(state, item) : [];
        if (item.allow_addons === true && isDosaItem(item) && availableAddons.length > 0) {
          openAddonSheet(item, availableAddons, {}, handlers.onAddConfigured);
        } else {
          handlers.onQuickAdd(item);
        }
      };
    });

    el.querySelectorAll("[data-open-addon]").forEach((b) => {
      b.onclick = () => {
        const item = state.menuItems.find((i) => String(i.id) === b.dataset.openAddon);
        if (!item) return;
        if (item.allow_addons !== true) return;
        const availableAddons = getAddonsForItem(state, item);
        openAddonSheet(item, availableAddons, {}, handlers.onAddConfigured);
      };
    });

    el.querySelectorAll("[data-inc]").forEach((b) => {
      b.onclick = () => {
        const item = state.menuItems.find((i) => String(i.id) === b.dataset.inc);
        if (item) handlers.onQuickAdd(item);
      };
    });

    el.querySelectorAll("[data-dec]").forEach((b) => {
      b.onclick = () => handlers.onQuickDec(b.dataset.dec);
    });
  }

  function openAddonSheet(item, addons, opts, onConfirm) {
    pendingItem = item;
    const preselected = new Set(((opts && opts.selectedAddons) || []).map((a) => a.name.toLowerCase()));
    const existingNote = (opts && opts.note) || "";
    const isEdit = Boolean(opts && opts.isEdit);

    document.getElementById("addon-item-name").textContent = isDosaItem(item)
      ? `Customize Dosa: ${item.item_name}`
      : `Add-ons: ${item.item_name}`;
    document.getElementById("addon-item-note").value = existingNote;

    const listEl = document.getElementById("addon-options");
    listEl.innerHTML = addons
      .map(
        (a, idx) => `
          <label class="addon-row">
            <span>
              <input type="checkbox" data-addon-idx="${idx}" ${preselected.has(a.name.toLowerCase()) ? "checked" : ""} />
              ${escapeHtml(a.name)}
            </span>
            <strong>+₹${a.price}</strong>
          </label>`
      )
      .join("");

    const confirmBtn = document.getElementById("btn-confirm-addon");
    const priceEl = document.getElementById("addon-item-price");

    function updateSummary() {
      let extra = 0;
      listEl.querySelectorAll("input:checked").forEach((chk) => {
        extra += addons[Number(chk.dataset.addonIdx)].price;
      });
      const total = item.price + extra;
      priceEl.textContent = `Base ₹${item.price} + Add-ons ₹${extra} = ₹${total}`;
      confirmBtn.textContent = isEdit ? `Update Item • ₹${total}` : `Add to Cart • ₹${total}`;
    }

    listEl.querySelectorAll("input").forEach((chk) => {
      chk.onchange = updateSummary;
    });
    updateSummary();

    document.getElementById("addon-modal").classList.remove("hidden");

    confirmBtn.onclick = () => {
      const selected = [];
      listEl.querySelectorAll("input:checked").forEach((chk) => {
        selected.push(addons[Number(chk.dataset.addonIdx)]);
      });
      const note = document.getElementById("addon-item-note").value.trim();
      onConfirm(pendingItem, selected, note);
      document.getElementById("addon-modal").classList.add("hidden");
    };
  }

  function escapeHtml(s) {
    return String(s ?? "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  return { renderCategories, renderMenu, getAddonsForItem, openAddonSheet, escapeHtml };
})();
