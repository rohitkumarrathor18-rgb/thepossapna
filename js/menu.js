window.QrMenu = (() => {
  let pendingItem = null;
  let jumpWired = false;

  function getCategoryVisual(raw) {
    if (window.QrEmojiPack && window.QrEmojiPack.getCategoryVisual) return window.QrEmojiPack.getCategoryVisual(raw);
    const s = String(raw || "").toLowerCase();
    if (s === "all") return { icon: "🍽️", tone: "tone-default" };
    if (s.includes("dosa") || s.includes("south") || s.includes("uttapam") || s.includes("idli"))
      return { icon: "🥞", tone: "tone-dosa" };
    if (s.includes("pizza")) return { icon: "🍕", tone: "tone-pizza" };
    if (s.includes("burger")) return { icon: "🍔", tone: "tone-pizza" };
    if (s.includes("sandwich") || s.includes("toast") || s.includes("pav") || s.includes("roll"))
      return { icon: "🥪", tone: "tone-sandwich" };
    if (s.includes("shake") || s.includes("lassi") || s.includes("falooda") || s.includes("cold") || s.includes("milk"))
      return { icon: "🥤", tone: "tone-shake" };
    if (s.includes("juice") || s.includes("mocktail") || s.includes("mojito") || s.includes("soda") || s.includes("lemon"))
      return { icon: "🍹", tone: "tone-juice" };
    if (s.includes("coffee") || s.includes("tea") || s.includes("chai") || s.includes("hot"))
      return { icon: "☕", tone: "tone-coffee" };
    if (s.includes("ice") || s.includes("kulfi") || s.includes("dessert") || s.includes("sweet") || s.includes("sundae"))
      return { icon: "🍨", tone: "tone-icecream" };
    if (s.includes("fries") || s.includes("snack") || s.includes("chaat") || s.includes("maggi") || s.includes("samosa"))
      return { icon: "🍟", tone: "tone-snack" };
    if (s.includes("noodle") || s.includes("chinese") || s.includes("manchurian") || s.includes("pasta"))
      return { icon: "🍜", tone: "tone-pizza" };
    if (s.includes("paneer") || s.includes("thali") || s.includes("rice") || s.includes("biryani"))
      return { icon: "🍛", tone: "tone-dosa" };
    return { icon: "🍴", tone: "tone-default" };
  }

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

  function wireJumpDrawerOnce() {
    if (jumpWired) return;
    jumpWired = true;
    const openBtn = document.getElementById("btn-menu-jump");
    const closeBtn = document.getElementById("btn-close-jump");
    const modal = document.getElementById("menu-jump-modal");
    if (openBtn && modal) {
      openBtn.onclick = () => modal.classList.remove("hidden");
    }
    if (closeBtn && modal) {
      closeBtn.onclick = () => modal.classList.add("hidden");
    }
    if (modal) {
      modal.addEventListener("click", (ev) => {
        if (ev.target === modal) modal.classList.add("hidden");
      });
    }
  }

  function renderCategories(state, onSelect) {
    wireJumpDrawerOnce();
    const el = document.getElementById("category-tabs");
    const cats = ["All", ...Array.from(new Set(state.menuItems.map((i) => i.category)))];

    el.innerHTML = cats
      .map((c) => {
        const vis = getCategoryVisual(c);
        return `
          <button class="cat-chip ${state.activeCategory === c ? "active" : ""}" data-cat="${escapeHtml(c)}" type="button">
            <span class="cat-ico-tile ${vis.tone}">${vis.icon}</span>
            <span>${escapeHtml(c)}</span>
          </button>`;
      })
      .join("");

    el.querySelectorAll(".cat-chip").forEach((btn) => {
      btn.onclick = () => onSelect(btn.dataset.cat);
    });

    // Populate Quick Menu Jump Drawer with item counts
    const jumpList = document.getElementById("menu-jump-list");
    const jumpModal = document.getElementById("menu-jump-modal");
    if (jumpList) {
      jumpList.innerHTML = cats
        .map((c) => {
          const vis = getCategoryVisual(c);
          const count =
            c === "All"
              ? state.menuItems.length
              : state.menuItems.filter((i) => i.category === c).length;
          return `
            <button class="jump-row ${state.activeCategory === c ? "active" : ""}" data-jump-cat="${escapeHtml(c)}" type="button">
              <span class="jump-row-left">
                <span style="font-size:20px;">${vis.icon}</span>
                <span>${escapeHtml(c)}</span>
              </span>
              <span class="jump-count">${count}</span>
            </button>`;
        })
        .join("");

      jumpList.querySelectorAll("[data-jump-cat]").forEach((btn) => {
        btn.onclick = () => {
          if (jumpModal) jumpModal.classList.add("hidden");
          onSelect(btn.dataset.jumpCat);
          window.scrollTo({ top: 0, behavior: "smooth" });
        };
      });
    }
  }

  function renderItemCard(state, item) {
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
             ${totalQty > 0 ? `+ ADD (${totalQty})` : "+ ADD"}
           </button>`;

    const addonBtn =
      availableAddons.length > 0 && !autoPopupDosa
        ? `<button class="btn-addon-chip" data-open-addon="${item.id}" type="button">✨ + Add-on</button>`
        : "";

    const vis = (window.QrEmojiPack && window.QrEmojiPack.getItemVisual) ? window.QrEmojiPack.getItemVisual(item) : getCategoryVisual(`${item.category} ${item.item_name}`);

    return `
      <div class="item-card ${totalQty > 0 ? "in-cart" : ""}">
        <div class="item-left">
          <div class="item-emoji-box ${vis.tone}">${vis.icon}</div>
          <div class="item-info">
            <div class="veg-row">
              <span class="veg-mark"></span>
              <span class="item-cat">${escapeHtml(item.category)}</span>
            </div>
            <div class="item-name">${escapeHtml(item.item_name)}</div>
            <div class="item-price-row">
              <span class="item-price">₹${item.price}</span>
            </div>
            ${autoPopupDosa ? `<div class="item-addons-hint">✨ Customisable • Tap + ADD</div>` : ""}
          </div>
        </div>
        <div class="item-actions-col">
          ${primaryAction}
          ${addonBtn}
        </div>
      </div>`;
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
      el.innerHTML = `<div class="state-box">😕 Koi dish nahi mili. Dusra naam search karein.</div>`;
      return;
    }

    if (state.activeCategory === "All" && !q) {
      const groups = {};
      for (const it of filtered) {
        if (!groups[it.category]) groups[it.category] = [];
        groups[it.category].push(it);
      }
      el.innerHTML = Object.entries(groups)
        .map(([cat, list]) => {
          const vis = getCategoryVisual(cat);
          return `
            <div class="cat-group-title">
              <span class="cat-group-left"><span>${vis.icon}</span> ${escapeHtml(cat)}</span>
              <span class="cat-group-count">${list.length} items</span>
            </div>
            ${list.map((item) => renderItemCard(state, item)).join("")}`;
        })
        .join("");
    } else {
      el.innerHTML = filtered.map((item) => renderItemCard(state, item)).join("");
    }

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
        if (!item || item.allow_addons !== true) return;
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
      ? `Customize ${item.item_name}`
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
