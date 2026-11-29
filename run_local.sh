#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/development/flutter/bin:$HOME/.npm-global/bin:$HOME/.pub-cache/bin:$HOME/.local/bin:$PATH"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Bersihkan sisa proses emulator lama bila ada agar port 8080/5000/9099 bebas
pkill -f "[c]loud-firestore-emulator" 2>/dev/null || true
pkill -f "[f]irebase emulators:start" 2>/dev/null || true

echo "Menyalakan Firebase Emulators (Auth, Firestore, Functions, Storage, Hosting)..."
firebase emulators:start --project demo-jadwal-ruangan --only auth,firestore,functions,storage,hosting &
EMU_PID=$!

cleanup() {
  kill "$EMU_PID" 2>/dev/null || true
  pkill -f "[c]loud-firestore-emulator" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

echo "Menunggu emulator siap..."
node -e '
const net = require("net");
const check = (port) => new Promise((res) => {
  const s = net.connect(port, "127.0.0.1", () => { s.destroy(); res(true); });
  s.on("error", () => res(false));
});
(async () => {
  for (let i = 0; i < 60; i++) {
    if (await check(8080) && await check(9099) && await check(5000)) process.exit(0);
    await new Promise(r => setTimeout(r, 1000));
  }
  process.exit(1);
})();
'

echo "Mengisi data seed (4 peran & 30 ruangan contoh)..."
(cd functions && \
  FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 \
  FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
  GCLOUD_PROJECT=demo-jadwal-ruangan \
  node lib/scripts/seed.js)

echo ""
echo "=============================================================="
echo " Aplikasi aktif di : http://127.0.0.1:5000"
echo " Layar TV (/papan) : http://127.0.0.1:5000/papan"
echo " Emulator UI       : http://127.0.0.1:4000"
echo " Superadmin        : 198001012005011001 / Password123!"
echo "=============================================================="
echo "Tekan Ctrl+C untuk menghentikan emulator."

wait "$EMU_PID"
