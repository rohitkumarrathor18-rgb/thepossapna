window.QrCart = (() => {
  function calcTotals(cart) {
    let count = 0;
    let total = 0;
    for (const c of cart) {
      count += c.qty;
      total += c.unitPrice * c.qty;
    }
    return { count, total };
  }

  function renderCartBar(state) {
    const bar = document.getElementById("cart-bar");
    const { count, total } = calcTotals(state.cart);
    if (count === 0) {
      bar.classList.add("hidden");
      return;
    }
    bar.classList.remove("hidden");
    document.getElementById("cart-bar-count").textContent = `${count} item${count > 1 ? "s" : ""}`;
    document.getElementById("cart-bar-total").textContent = `₹${total}`;
  }

  function renderCheckoutSheet(state, handlers) {
    const listEl = document.getElementById("cart-items-list");
    const { total } = calcTotals(state.cart);
    document.getElementById("checkout-total").textContent = `₹${total}`;

    const labelEl = document.getElementById("checkout-selected-label");
    if (state.orderMode === "TAKEAWAY") {
      labelEl.textContent = "Takeaway / Parcel";
    } else if (state.selectedTable) {
      labelEl.textContent = `${state.selectedTable.table_name} (${state.selectedTable.zone_name})`;
    } else {
      labelEl.textContent = "Table not selected";
    }

    if (!state.cart.length) {
      listEl.innerHTML = `<div class="muted">Your cart is empty.</div>`;
      return;
    }

    listEl.innerHTML = state.cart
      .map((entry, idx) => {
        const addonNames = entry.addons.map((a) => `+${a.name} (+₹${a.price})`).join(" • ");
        const sub = [entry.note, addonNames].filter(Boolean).join(" • ");
        const hasAddons = (entry.item.allow_addons === true || entry.addons.length > 0) && window.QrMenu.getAddonsForItem(state, entry.item).length > 0;
        const addonLabel = entry.addons.length ? `Edit Add-on (${entry.addons.length})` : "+ Add-on";
        return `
          <div class="cart-row">
            <div style="flex:1;min-width:0;">
              <strong>${window.QrMenu.escapeHtml(entry.item.item_name)}</strong>
              ${sub ? `<div class="muted">${window.QrMenu.escapeHtml(sub)}</div>` : ""}
              <div class="muted">₹${entry.unitPrice} × ${entry.qty} = ₹${entry.unitPrice * entry.qty}</div>
              ${hasAddons ? `<button class="btn-addon-chip mt-6" data-cart-addon="${idx}" type="button">${addonLabel}</button>` : ""}
            </div>
            <div class="qty-box">
              <button data-cart-dec="${idx}" type="button">−</button>
              <span>${entry.qty}</span>
              <button data-cart-inc="${idx}" type="button">+</button>
            </div>
          </div>`;
      })
      .join("");

    listEl.querySelectorAll("[data-cart-inc]").forEach((b) => {
      b.onclick = () => handlers.onChangeQty(Number(b.dataset.cartInc), 1);
    });
    listEl.querySelectorAll("[data-cart-dec]").forEach((b) => {
      b.onclick = () => handlers.onChangeQty(Number(b.dataset.cartDec), -1);
    });
    listEl.querySelectorAll("[data-cart-addon]").forEach((b) => {
      b.onclick = () => handlers.onEditCartAddons(Number(b.dataset.cartAddon));
    });
  }

  return { calcTotals, renderCartBar, renderCheckoutSheet };
})();
