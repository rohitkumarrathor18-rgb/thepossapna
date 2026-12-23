window.QrEmojiPack = (() => {
  const CATEGORY_MAP = {
    "all": { icon: "🍽️", tone: "tone-default" },
    "add on": { icon: "✨", tone: "tone-default" },
    "burger": { icon: "🍔", tone: "tone-pizza" },
    "chilli paneer": { icon: "🌶️", tone: "tone-dosa" },
    "chowmin": { icon: "🍜", tone: "tone-pizza" },
    "cold coffee": { icon: "🧋", tone: "tone-coffee" },
    "dosa": { icon: "🌯", tone: "tone-dosa" },
    "french fries": { icon: "🍟", tone: "tone-snack" },
    "idli": { icon: "🥣", tone: "tone-dosa" },
    "juice": { icon: "🧃", tone: "tone-juice" },
    "lassi": { icon: "🥛", tone: "tone-shake" },
    "maggie": { icon: "🍜", tone: "tone-snack" },
    "manchurian": { icon: "🧆", tone: "tone-pizza" },
    "momos": { icon: "🥟", tone: "tone-snack" },
    "other": { icon: "🍽️", tone: "tone-default" },
    "pasta": { icon: "🍝", tone: "tone-pizza" },
    "pizza": { icon: "🍕", tone: "tone-pizza" },
    "sandwich": { icon: "🥪", tone: "tone-sandwich" },
    "shake": { icon: "🥤", tone: "tone-shake" },
    "uttapam": { icon: "🥞", tone: "tone-dosa" }
  };

  // Exact fixed emoji for every live menu item (normalized lowercase name)
  const EXACT_ITEM_MAP = {
    // Add on
    "butter": { icon: "🧈", tone: "tone-snack" },
    "cheese": { icon: "🧀", tone: "tone-snack" },

    // Burger
    "veg burger": { icon: "🍔", tone: "tone-pizza" },
    "cheese burger": { icon: "🍔", tone: "tone-pizza" },
    "cheese corn burger": { icon: "🍔", tone: "tone-pizza" },
    "paneer burger": { icon: "🍔", tone: "tone-pizza" },
    "paneer cheese burger": { icon: "🍔", tone: "tone-pizza" },
    "jumbo burger": { icon: "🍔", tone: "tone-pizza" },
    "sapna special burger": { icon: "🍔", tone: "tone-pizza" },

    // Chilli Paneer
    "dry chilli paneer": { icon: "🥘", tone: "tone-dosa" },
    "gravy chilli paneer": { icon: "🍛", tone: "tone-dosa" },
    "cheese chilli paneer": { icon: "🌶️", tone: "tone-dosa" },

    // Chowmin
    "masala chowmin": { icon: "🍜", tone: "tone-pizza" },
    "corn chowmin": { icon: "🍜", tone: "tone-pizza" },
    "cheese chowmin": { icon: "🍜", tone: "tone-pizza" },
    "paneer chowmin": { icon: "🍜", tone: "tone-pizza" },
    "sapna special chowmin": { icon: "🍜", tone: "tone-pizza" },

    // Cold Coffee
    "simple coffee": { icon: "☕", tone: "tone-coffee" },
    "cold coffee with ice cream": { icon: "🍨", tone: "tone-coffee" },
    "chocolate cold coffee": { icon: "🧋", tone: "tone-coffee" },
    "oreo chocolate coffee": { icon: "🍪", tone: "tone-coffee" },

    // Dosa
    "plain dosa": { icon: "🫓", tone: "tone-dosa" },
    "plain maisur dosa": { icon: "🫓", tone: "tone-dosa" },
    "plain pudina dosa": { icon: "🫓", tone: "tone-dosa" },
    "plian paneer dosa": { icon: "🫓", tone: "tone-dosa" },
    "plain paneer dosa": { icon: "🫓", tone: "tone-dosa" },
    "masala dosa": { icon: "🌯", tone: "tone-dosa" },
    "masala maisur dosa": { icon: "🌯", tone: "tone-dosa" },
    "masala paneer dosa": { icon: "🌯", tone: "tone-dosa" },
    "masala pudina dosa": { icon: "🌯", tone: "tone-dosa" },
    "special dosa": { icon: "🌯", tone: "tone-dosa" },

    // French Fries
    "salted fries": { icon: "🍟", tone: "tone-snack" },
    "masala fries": { icon: "🍟", tone: "tone-snack" },
    "peri peri fries": { icon: "🍟", tone: "tone-snack" },
    "cheese fries": { icon: "🍟", tone: "tone-snack" },

    // Idli
    "idli sambhar": { icon: "🥣", tone: "tone-dosa" },
    "masala idli": { icon: "🍛", tone: "tone-dosa" },

    // Juice
    "pineapple juice": { icon: "🍍", tone: "tone-juice" },
    "mosambi juice": { icon: "🍊", tone: "tone-juice" },
    "mix juice": { icon: "🍹", tone: "tone-juice" },

    // Lassi
    "plain lassi": { icon: "🥛", tone: "tone-shake" },
    "jambo lassi": { icon: "🥛", tone: "tone-shake" },
    "jumbo lassi": { icon: "🥛", tone: "tone-shake" },
    "kesar lassi": { icon: "🍯", tone: "tone-shake" },
    "mango lassi": { icon: "🥭", tone: "tone-shake" },
    "rose lassi": { icon: "🌹", tone: "tone-shake" },
    "choco lassi": { icon: "🍫", tone: "tone-shake" },
    "special lassi": { icon: "🍨", tone: "tone-shake" },

    // Maggie
    "masala maggie": { icon: "🍜", tone: "tone-snack" },
    "corn maggie": { icon: "🍜", tone: "tone-snack" },
    "cheese maggie": { icon: "🍜", tone: "tone-snack" },
    "paneer maggie": { icon: "🍜", tone: "tone-snack" },
    "sapna special maggie": { icon: "🍜", tone: "tone-snack" },

    // Manchurian
    "dry manchurian": { icon: "🧆", tone: "tone-pizza" },
    "gravy manchurian": { icon: "🍲", tone: "tone-pizza" },
    "nudals manchurian": { icon: "🍜", tone: "tone-pizza" },
    "noodles manchurian": { icon: "🍜", tone: "tone-pizza" },
    "paneer manchurian": { icon: "🧆", tone: "tone-pizza" },
    "sapna special manchurian": { icon: "🥘", tone: "tone-pizza" },

    // Momos
    "veg momo": { icon: "🥟", tone: "tone-snack" },
    "corn momo": { icon: "🥟", tone: "tone-snack" },
    "paneer momo": { icon: "🥟", tone: "tone-snack" },
    "cheese momo": { icon: "🥟", tone: "tone-snack" },
    "tandoori momo": { icon: "🥟", tone: "tone-snack" },

    // Other
    "cheese balls": { icon: "🧀", tone: "tone-snack" },
    "paneer balls": { icon: "🧆", tone: "tone-snack" },
    "chinese bhel": { icon: "🥗", tone: "tone-snack" },
    "pav bhaji": { icon: "🥘", tone: "tone-dosa" },
    "sweet corn": { icon: "🌽", tone: "tone-snack" },

    // Pasta
    "masala pasta": { icon: "🍝", tone: "tone-pizza" },
    "corn pasta": { icon: "🍝", tone: "tone-pizza" },
    "cheese pasta": { icon: "🍝", tone: "tone-pizza" },
    "paneer pasta": { icon: "🍝", tone: "tone-pizza" },
    "special pasta": { icon: "🍝", tone: "tone-pizza" },

    // Pizza
    "margrita pizza": { icon: "🍕", tone: "tone-pizza" },
    "margherita pizza": { icon: "🍕", tone: "tone-pizza" },
    "onion pizza": { icon: "🍕", tone: "tone-pizza" },
    "capsicum pizza": { icon: "🍕", tone: "tone-pizza" },
    "cheese corn pizza": { icon: "🍕", tone: "tone-pizza" },
    "veg mix pizza": { icon: "🍕", tone: "tone-pizza" },
    "double cheese pizza": { icon: "🍕", tone: "tone-pizza" },
    "paneer pizza": { icon: "🍕", tone: "tone-pizza" },
    "pasta pizza": { icon: "🍕", tone: "tone-pizza" },
    "chinese pizza": { icon: "🍕", tone: "tone-pizza" },
    "paneer panjabi pizza": { icon: "🍕", tone: "tone-pizza" },
    "italian pizza": { icon: "🍕", tone: "tone-pizza" },
    "sapna special pizza": { icon: "🍕", tone: "tone-pizza" },

    // Sandwich
    "veg sandwich": { icon: "🥪", tone: "tone-sandwich" },
    "veg cheese sandwich": { icon: "🥪", tone: "tone-sandwich" },
    "corn masala sandwich": { icon: "🥪", tone: "tone-sandwich" },
    "paneer sandwich": { icon: "🥪", tone: "tone-sandwich" },
    "jain sandwich": { icon: "🥪", tone: "tone-sandwich" },
    "cheese corn sandwich": { icon: "🥪", tone: "tone-sandwich" },
    "cheese grill sandwich": { icon: "🥪", tone: "tone-sandwich" },
    "sapna special sandwich": { icon: "🥪", tone: "tone-sandwich" },
    "chocolate sandwich": { icon: "🍫", tone: "tone-sandwich" },
    "chocolate cheese sandwich": { icon: "🍫", tone: "tone-sandwich" },

    // Shake (20 distinct flavor emojis)
    "anjeer shake": { icon: "🌰", tone: "tone-shake" },
    "banana shake": { icon: "🍌", tone: "tone-shake" },
    "black current shake": { icon: "🍇", tone: "tone-shake" },
    "blackcurrant shake": { icon: "🍇", tone: "tone-shake" },
    "blueberry shake": { icon: "🫐", tone: "tone-shake" },
    "butterscotch shake": { icon: "🍮", tone: "tone-shake" },
    "chikoo shake": { icon: "🧋", tone: "tone-shake" },
    "chocolate shake": { icon: "🍫", tone: "tone-shake" },
    "kitkat shake": { icon: "🍫", tone: "tone-shake" },
    "kivi shake": { icon: "🥝", tone: "tone-shake" },
    "kiwi shake": { icon: "🥝", tone: "tone-shake" },
    "litchi shake": { icon: "��", tone: "tone-shake" },
    "mango shake": { icon: "🥭", tone: "tone-shake" },
    "milk shake": { icon: "🥛", tone: "tone-shake" },
    "orange shake": { icon: "🍊", tone: "tone-shake" },
    "oreo shake": { icon: "🍪", tone: "tone-shake" },
    "paan shake": { icon: "🍃", tone: "tone-shake" },
    "papita shake": { icon: "🍈", tone: "tone-shake" },
    "pineapple shake": { icon: "🍍", tone: "tone-shake" },
    "sitafal shake": { icon: "🍏", tone: "tone-shake" },
    "strawberry shake": { icon: "🍓", tone: "tone-shake" },
    "vanilla shake": { icon: "🍦", tone: "tone-shake" },

    // Uttapam
    "plain uttapam": { icon: "🥞", tone: "tone-dosa" },
    "masala uttapam": { icon: "🥞", tone: "tone-dosa" },
    "plain paneer uttapam": { icon: "🥞", tone: "tone-dosa" },
    "masala paneer uttapam": { icon: "🥞", tone: "tone-dosa" },
    "onion uttapam": { icon: "🧅", tone: "tone-dosa" },
    "coconut uttapam": { icon: "🥥", tone: "tone-dosa" },
    "sapna special uttapam": { icon: "🥞", tone: "tone-dosa" }
  };

  function norm(s) {
    return String(s || "").trim().toLowerCase().replace(/\s+/g, " ");
  }

  function getCategoryVisual(rawCat) {
    const key = norm(rawCat);
    if (CATEGORY_MAP[key]) return CATEGORY_MAP[key];
    if (key.includes("pizza")) return { icon: "🍕", tone: "tone-pizza" };
    if (key.includes("burger")) return { icon: "🍔", tone: "tone-pizza" };
    if (key.includes("sandwich")) return { icon: "🥪", tone: "tone-sandwich" };
    if (key.includes("cold coffee") || key.includes("coffee")) return { icon: "🧋", tone: "tone-coffee" };
    if (key.includes("tea") || key.includes("chai")) return { icon: "☕", tone: "tone-coffee" };
    if (key.includes("dosa")) return { icon: "🌯", tone: "tone-dosa" };
    if (key.includes("uttapam")) return { icon: "🥞", tone: "tone-dosa" };
    if (key.includes("idli")) return { icon: "🥣", tone: "tone-dosa" };
    if (key.includes("momo")) return { icon: "🥟", tone: "tone-snack" };
    if (key.includes("fries")) return { icon: "🍟", tone: "tone-snack" };
    if (key.includes("chowm") || key.includes("noodl") || key.includes("maggi")) return { icon: "🍜", tone: "tone-pizza" };
    if (key.includes("pasta")) return { icon: "🍝", tone: "tone-pizza" };
    if (key.includes("manchurian")) return { icon: "🧆", tone: "tone-pizza" };
    if (key.includes("chilli") || key.includes("paneer")) return { icon: "🌶️", tone: "tone-dosa" };
    if (key.includes("lassi")) return { icon: "🥛", tone: "tone-shake" };
    if (key.includes("juice")) return { icon: "🧃", tone: "tone-juice" };
    if (key.includes("shake")) return { icon: "🥤", tone: "tone-shake" };
    if (key.includes("ice") || key.includes("kulfi") || key.includes("dessert")) return { icon: "🍨", tone: "tone-icecream" };
    return { icon: "🍽️", tone: "tone-default" };
  }

  function getItemVisual(item) {
    const nameKey = norm(item && (item.item_name || item.name));
    if (EXACT_ITEM_MAP[nameKey]) return EXACT_ITEM_MAP[nameKey];

    const catKey = norm(item && item.category);
    // Smart keyword fallback for future newly-added items
    if (nameKey.includes("mango")) return { icon: "🥭", tone: "tone-shake" };
    if (nameKey.includes("strawberry")) return { icon: "🍓", tone: "tone-shake" };
    if (nameKey.includes("banana")) return { icon: "🍌", tone: "tone-shake" };
    if (nameKey.includes("pineapple")) return { icon: "🍍", tone: "tone-juice" };
    if (nameKey.includes("orange") || nameKey.includes("mosambi")) return { icon: "🍊", tone: "tone-juice" };
    if (nameKey.includes("kiwi") || nameKey.includes("kivi")) return { icon: "🥝", tone: "tone-shake" };
    if (nameKey.includes("blueberry")) return { icon: "🫐", tone: "tone-shake" };
    if (nameKey.includes("oreo")) return { icon: "🍪", tone: "tone-shake" };
    if (nameKey.includes("choco") || nameKey.includes("kitkat")) return { icon: "🍫", tone: "tone-shake" };
    if (nameKey.includes("vanilla") || nameKey.includes("ice cream")) return { icon: "🍦", tone: "tone-icecream" };
    if (nameKey.includes("corn")) return { icon: "🌽", tone: "tone-snack" };
    if (nameKey.includes("pav bhaji")) return { icon: "🥘", tone: "tone-dosa" };
    if (nameKey.includes("momo")) return { icon: "🥟", tone: "tone-snack" };
    if (nameKey.includes("fries")) return { icon: "🍟", tone: "tone-snack" };
    if (nameKey.includes("coffee")) return { icon: "🧋", tone: "tone-coffee" };
    if (nameKey.includes("pizza")) return { icon: "🍕", tone: "tone-pizza" };
    if (nameKey.includes("burger")) return { icon: "🍔", tone: "tone-pizza" };
    if (nameKey.includes("sandwich")) return { icon: "🥪", tone: "tone-sandwich" };
    if (nameKey.includes("pasta")) return { icon: "🍝", tone: "tone-pizza" };
    if (nameKey.includes("dosa")) return { icon: "🌯", tone: "tone-dosa" };
    if (nameKey.includes("uttapam")) return { icon: "🥞", tone: "tone-dosa" };
    if (nameKey.includes("idli")) return { icon: "🥣", tone: "tone-dosa" };

    return getCategoryVisual(catKey || nameKey);
  }

  return { getCategoryVisual, getItemVisual };
})();
