# Free install route — no new Mac, iPhone 15 Pro Max iOS 27.2.1

## How it works (3 pieces)
1. **GitHub Actions** (cloud Mac, Xcode 27 runner `xcode-27`) compiles an **unsigned .ipa**. No Apple ID/password in GitHub, ever.
2. **SideStore** on iPhone signs it with your **free Apple ID** and refreshes on-device (LocalDevVPN). AltStore Classic also works but needs AltServer running on iMac same Wi-Fi to refresh.
3. Free Apple limits (Apple, unavoidable): **7-day expiry, max 3 sideloaded apps/device (SideStore counts as 1, so LiDAR + 1 spare), 10 App IDs/7 days, 3 devices.** Refresh before day 7 or app won't open (data kept if you refresh, don't delete).

Cost: public GitHub repo = standard macOS runner free/unlimited. Private repo = ~193 free macOS min/mo on Free plan, this build ~5-15 min, so also effectively free. Public = anyone can see source (no secrets in it). Recommend **private** first.

## Martin-only clicks
### A. GitHub (once, ~5 min)
1. github.com → Sign up / Sign in (your account — I can't create it).
2. New repository → name `lidar-room-scan` → **Private** → Create (no README/.gitignore).
3. Tell Agenta the repo URL / username. Agenta pushes the prepared local repo, or you upload: repo → uploading an existing file → drag project folder contents.
   - Prepared locally: `~/workspace/local-ai/lidar-room-scan/` git commit ready, workflow `.github/workflows/build-unsigned-ipa.yml`.
4. Repo → **Actions** tab → enable workflows if prompted → **Build unsigned IPA → Run workflow**.
5. Wait green → open run → **Artifacts → LidarRoomScan-unsigned-ipa** download → unzip → `LidarRoomScan-unsigned.ipa`. AirDrop/save to iPhone Files.
   - If build fails (first compile ever): send Agenta the red log; fix is code-side, no new clicks beyond re-run.

### B. SideStore (once, needs iMac + cable ~15 min; do after render, light install)
1. iPhone App Store → install **LocalDevVPN** → open → Connect → Allow.
2. iPhone Settings → Privacy & Security → **Developer Mode On** → restart → Turn On.
3. iMac: install **iloader** (iloader.app) — current SideStore installer, replaces AltServer/JitterbugPair.
4. Plug iPhone USB-C → unlock → **Trust** → passcode.
5. iloader → sign in **your Apple ID** (only you type password/2FA; consider spare Apple ID) → select iPhone → **Install SideStore** (Nightly if offered for iOS 27) → **Manage Pairing File → Place** next to SideStore.
6. iPhone Settings → General → VPN & Device Management → your Apple ID → **Trust**.
7. LocalDevVPN Connect → open SideStore → sign in same Apple ID → My Apps → tap **7 DAYS** refresh once.

### C. Install LiDAR app
1. LocalDevVPN Connect, Wi-Fi on.
2. SideStore → My Apps → **+** → pick `LidarRoomScan-unsigned.ipa` → wait sign/install.
3. Open app → allow Camera. Scan.
4. **Every <7 days:** LocalDevVPN Connect → SideStore → Refresh All. Set weekly phone reminder day 6. If SideStore itself expires, redo B3-B7 with cable.

### Dad
Same IPA + his own SideStore/free Apple ID on his phone (needs LiDAR Pro model to scan; non-LiDAR = app shows LiDAR Required). Each phone separate 3-app/7-day limits. No $99 needed.

## Risks / honest limits
1. First compile unproven — Swift/RoomPlan errors possible, fixable via log.
2. SideStore on iOS 27.2.1: recent guides report working with nightly + iloader + LocalDevVPN; pairing-file errors possible, fix = re-Place pairing file via iloader.
3. Never put Apple ID password in GitHub secrets for this route — signing stays on phone.
4. AltStore fallback: AltServer on iMac (macOS 11+), same Wi-Fi auto-refresh; more computer dependence than SideStore.
