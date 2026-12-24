window.QrAutoGeo = (() => {
  let cachedGeofence = null;
  let lastCoords = null;
  let lastCoordsAt = 0;
  let inFlightPromise = null;
  let watchId = null;
  let gestureArmed = false;
  let booted = false;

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

  function setUi(kind, longText, shortText) {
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

  async function loadGeofence(force) {
    if (!force && cachedGeofence && cachedGeofence.lat != null && cachedGeofence.lng != null) {
      return cachedGeofence;
    }
    try {
      if (window.QrApi && window.QrApi.fetchCafeGeofence) {
        const g = await window.QrApi.fetchCafeGeofence();
        if (g) cachedGeofence = g;
      }
    } catch {}
    return cachedGeofence;
  }

  function evaluatePosition(coords, geo) {
    const radiusM = Number((geo && geo.radiusM) || 100) || 100;
    const dist = haversineMeters(coords.latitude, coords.longitude, geo.lat, geo.lng);
    const accBuffer = Math.min(Number(coords.accuracy || 0), 30);
    const effectiveDist = Math.max(0, dist - accBuffer);
    const dRound = Math.round(dist);
    const inside = effectiveDist <= radiusM;
    if (inside) {
      setUi("ok", `📍 Verified: Cafe ke andar (${dRound}m / ${radiusM}m)`, `📍 ${dRound}m ✓`);
    } else {
      setUi("bad", `📍 Aap ${dRound}m door hain — Order sirf ${radiusM}m ke andar allow hai`, `📍 ${dRound}m ✕`);
    }
    return { inside, dist, dRound, radiusM };
  }

  function startWatcher(geo) {
    if (watchId != null || !navigator.geolocation) return;
    try {
      watchId = navigator.geolocation.watchPosition(
        (pos) => {
          lastCoords = pos.coords;
          lastCoordsAt = Date.now();
          if (geo && geo.lat != null && geo.lng != null) {
            evaluatePosition(pos.coords, geo);
          }
        },
        () => {},
        { enableHighAccuracy: false, maximumAge: 20000, timeout: 15000 }
      );
    } catch {}
  }

  function getPositionSafariSafe() {
    if (inFlightPromise) return inFlightPromise;
    inFlightPromise = new Promise((resolve, reject) => {
      if (!navigator.geolocation) {
        reject({ code: 0, message: "No geolocation" });
        return;
      }
      let settled = false;
      function doneOk(pos) {
        if (settled) return;
        settled = true;
        lastCoords = pos.coords;
        lastCoordsAt = Date.now();
        resolve(pos);
      }
      function doneErr(err) {
        if (settled) return;
        settled = true;
        reject(err || { code: 2 });
      }
      // Step 1: Try high accuracy quickly (5.5s), fallback to Wi-Fi/Network for indoor Safari
      navigator.geolocation.getCurrentPosition(
        doneOk,
        (err) => {
          if (err && err.code === 1) {
            doneErr(err);
            return;
          }
          navigator.geolocation.getCurrentPosition(
            doneOk,
            doneErr,
            { enableHighAccuracy: false, timeout: 10000, maximumAge: 60000 }
          );
        },
        { enableHighAccuracy: true, timeout: 5500, maximumAge: 15000 }
      );
    }).finally(() => {
      inFlightPromise = null;
    });
    return inFlightPromise;
  }

  function armFirstTapAutoDetect() {
    if (gestureArmed) return;
    gestureArmed = true;
    const onFirstGesture = () => {
      window.removeEventListener("touchstart", onFirstGesture, true);
      window.removeEventListener("pointerdown", onFirstGesture, true);
      window.removeEventListener("click", onFirstGesture, true);
      gestureArmed = false;
      if (!lastCoords || Date.now() - lastCoordsAt > 45000) {
        refresh(false);
      }
    };
    window.addEventListener("touchstart", onFirstGesture, { capture: true, passive: true });
    window.addEventListener("pointerdown", onFirstGesture, { capture: true, passive: true });
    window.addEventListener("click", onFirstGesture, { capture: true, passive: true });
  }

  async function refresh(forceGeoFetch) {
    const geo = await loadGeofence(Boolean(forceGeoFetch));
    if (!geo || geo.lat == null || geo.lng == null || Number.isNaN(geo.lat) || Number.isNaN(geo.lng)) {
      setUi("neutral", "📍 Cafe GPS POS se set nahi hai (Open Mode)", "📍 GPS Off");
      return { ok: true, openMode: true };
    }
    if (!navigator.geolocation) {
      setUi("bad", "📍 Browser mein GPS nahi hai (HTTPS Safari/Chrome use karein)", "📍 No GPS");
      return { ok: false, reason: "unsupported" };
    }

    if (lastCoords && Date.now() - lastCoordsAt < 45000) {
      const ev = evaluatePosition(lastCoords, geo);
      startWatcher(geo);
      return { ok: ev.inside, ...ev };
    }

    setUi("neutral", "📍 Cafe location auto-detect ho rahi hai...", "📍 Detecting...");
    try {
      const pos = await getPositionSafariSafe();
      const ev = evaluatePosition(pos.coords, geo);
      startWatcher(geo);
      return { ok: ev.inside, ...ev };
    } catch (err) {
      if (err && err.code === 1) {
        setUi("bad", "📍 Safari Location Blocked — Tap karke Allow karein", "📍 Allow GPS");
      } else {
        setUi("bad", "📍 Location detect nahi hui — Tap karke GPS check karein", "📍 Tap GPS");
        armFirstTapAutoDetect();
      }
      return { ok: false, err };
    }
  }

  async function verifyAction(actionLabel, showToastFn) {
    const res = await refresh(true);
    if (res.openMode || res.ok) return true;
    if (res.dRound != null && res.radiusM != null) {
      if (showToastFn) {
        showToastFn(`📍 Aap cafe se ${res.dRound}m door hain — ${actionLabel} sirf ${res.radiusM}m ke andar allow hai`);
      }
    } else if (res.err && res.err.code === 1) {
      if (showToastFn) {
        showToastFn(`📍 ${actionLabel} ke liye Safari Settings / Popup mein Location Allow karein`);
      }
    } else {
      if (showToastFn) {
        showToastFn("📍 GPS detect nahi hua — Phone Location ON karke phir try karein");
      }
    }
    return false;
  }

  function autoStart() {
    if (booted) return;
    booted = true;
    armFirstTapAutoDetect();
    refresh(true);
    document.addEventListener("visibilitychange", () => {
      if (!document.hidden && (!lastCoords || Date.now() - lastCoordsAt > 45000)) {
        refresh(false);
      }
    });
  }

  return { haversineMeters, setUi, refresh, verifyAction, autoStart };
})();
