# GREYFRAME.in CRM — Native Apple App (iPhone + Mac)

Photographer-side only. No client app. All data stays on your device (offline, no account, no network calls).

## What's inside
- Dashboard: pending balance, this-month income, upcoming events
- Bookings: client, phone, Lead Source dropdown (Individual / Online / Walk-In), booking date, Event Type dropdown (Wedding, Reception, Engagement, Birthday, Baby Shower, Maternity, Portrait, Corporate, Other + custom add, saved for future), function date, venue, package, total, payments (advance + more), balance, Function Day Payment, Balance Amount + balance date (auto-fill button), booking status, Google Drive link (auto-save), team members role-wise (Photographer / Videographer / Candid Photographer / Cinematographer, name(s) per role)
- Team names are private by default — sent to client only if you turn ON "Share team names with client"
- Send to client: Share text, SMS, WhatsApp, PDF invoice
- Sync tab: create a sync pack file, attach it in your Muse chat weekly and say "sync pannu"; import backup JSON anytime
- Crystal-glass UI: grey + black, laser shine, GREYFRAME.in logo + app icon

## Install on your iPhone 13 (using your Mac + Xcode)

1. Unzip `GREYFRAME-CRM-Native.zip` on your Mac.
2. Open `GREYFRAME-CRM/GREYFRAMECRM.xcodeproj` in Xcode (free from the Mac App Store; use a recent version, Xcode 15 or newer).
3. In Xcode, click the project name **GREYFRAMECRM** (top-left) → target **GREYFRAMECRM** → **Signing & Capabilities** tab.
4. Tick **Automatically manage signing** and choose your **Team**: your Apple ID. If it's not listed: Xcode → Settings → Accounts → **+** → sign in with your Apple ID, then select it as Team.
   - If you see a bundle ID error, change **Bundle Identifier** to something unique, e.g. `in.greyframe.crm.yourname`.
5. Connect your iPhone 13 to the Mac with a cable. Unlock the phone and tap **Trust** if asked.
6. On the iPhone: Settings → Privacy & Security → **Developer Mode** → turn ON → restart phone when asked → confirm Turn On. (Needed once for apps installed from Xcode.)
7. In Xcode's top bar, select your iPhone as the run destination (next to the ▶ button).
8. Press **▶ Run** (Cmd+R). First build takes a minute. The app installs and opens on your phone.
9. If the phone says "Untrusted Developer": Settings → General → VPN & Device Management → your Apple ID → **Trust**.

## Important: free Apple ID vs paid developer account
- **Free Apple ID:** the app works, but signing expires after **7 days** — after that the app won't open until you connect the phone to your Mac and press ▶ Run in Xcode again (your data stays). Max 3 such apps at a time.
- **Paid Apple Developer account (US$99/year):** signing lasts 1 year, no weekly re-run needed, and you can use TestFlight.
- Tip: once a week when you sync with Muse, also re-run from Xcode — same routine.

## Run on your Mac instead / also
- In Xcode's run destination, choose **My Mac**, press ▶ Run. Same app, same features. (Mac data and iPhone data are separate; use Sync pack export/import to move data between them.)

## Weekly sync with Muse
1. In the app: **Sync** tab → **Create Sync Pack** → **Share / Save Sync Pack** (save to Files or share to yourself).
2. Attach that `greyframe-sync-YYYY-MM-DD.json` file in your Muse chat and say **"sync pannu"** — Muse updates the online CRM.
3. The badge/count shows changes since your last sync pack.

## Notes
- Requires iOS 17+ (iPhone/iPad only).
- Data file: app's Application Support folder (`greyframe-crm.json`). Deleting the app deletes its data — export a sync pack as backup regularly.
- This project was prepared without compiling (no Xcode on the build machine), so if Xcode shows any error on first build, screenshot it and send it to Muse — it will be fixed.

## v2 structure update
Tabs: Today (greeting, summary, auto To do + Checklist), Bookings, Calendar
(month view), Enquiries (confirm / follow-up / WhatsApp / SMS), Production
pipeline with per-booking checklist, More (payments, reports, team, custom
event types, Sync with Muse, settings). Serif + silver/platinum on
crystal-glass grey/black. Checklist/follow-up included in sync pack v3.
Not compiled here — first build in Xcode on your Mac; screenshot any error.

## v2.1 update
- Gold accent removed — silver/platinum on crystal-glass grey/black.
- **Google Sync** (More): Sheets sync, Drive backup/restore via your own
  Apps Script web app (setup: greyframe-android-app/google-sync/SETUP.md).
- **Apple Calendar** (EventKit): booking detail-la Add to Apple Calendar,
  More-la Sync All to Apple Calendar — duplicates varadhu, update dhaan aagum.
  First time calendar permission kekkum.

## v2.2 update (mirror of Android v2.2)
- **Exposing** module: other-studio shoots (date/end date, name, category
  Photo/C.Photo/Video/C.Video/Help, amount, balance, Paid/Not Paid),
  month grouping, pending totals, mark paid. Today + More shortcuts with
  silver dot badge that clears when the screen is opened.
- **Album Editing** module: person (custom dropdown, persons managed in
  More), function, group/solo sheets, rate per sheet (default ₹80),
  calculated total with override, Paid/Not Paid, month grouping, dot badge.
- Today To do: whole-card tap opens the booking/module; exposing
  (today/tomorrow/unpaid) and unpaid album work appear as todos.
  Calendar shows exposing dots + day/upcoming rows. More payments totals
  include pending own + exposing + album.
- **Premium PDF**: dark header with white logo, serif Booking Details,
  photo strip, payment summary, team (only if sharing ON), drive link,
  dark footer. Pick up to 3 PDF photos in booking detail (PhotosPicker);
  without photos a grey gradient placeholder shows.
- **Sync pack v4**: bookings (incl. photos/importHash) + exposing +
  albumEditing + albumPersons; import merges by ID, newer wins.
  Android packs (millis dates) also import.
- **Google Sync**: payload includes exposing/albumEditing/albumPersons.
  "Import from my Google Sheet" (import_existing) reads Own / Album /
  Exposing tabs (multi-day dates like 21,22.11.2026 supported, dedupe by
  hash, summary shown). CSV file import also available in More.
- Silver/grey/black only. Not compiled here — first build in Xcode on
  your Mac; screenshot any error.

## v2.3 update (mirror of Android v2.3)
- **Exposing / Album Editing tables**: column header + table-like rows
  (Exposing: Date/Name/Category/Amount/Paid; Album: Person/Function/
  Group/Solo/Total/Paid), month separator bands with month total +
  pending, Paid = green pill / Not paid = red pill. Row tap = edit,
  pill tap = toggle paid.
- **Montserrat font** everywhere (Regular/Medium/SemiBold/Bold/Italic
  TTFs in `GREYFRAMECRM/Fonts/`, registered via `Info.plist`
  UIAppFonts + runtime registration; system-font fallback if missing).
- **Settings → Client share links**: Instagram link + Studio page link.
  Set panna, share message (WhatsApp/SMS/text) keezhayum PDF footer
  melayum varum; set pannalana varadhu.
- **Settings → Theme**: Auto / White / Dark, saved. White theme =
  white/grey glass, dark text, black logo.
- **Settings → App Lock**: PIN set/change/off (4-8 digits, SHA-256
  hash only), optional Face ID / Touch ID unlock, re-locks after
  1 minute in background.
- **Client Expenses (private)** in booking detail: add/delete, total
  expenses, net profit (Total − Expenses). Client message / PDF /
  Google payload-la varadhu; sync-pack backup-la mattum irukkum.
- **App icon**: dark glass, silver GF monogram + camera corners.
- Silver/grey/black only, no gold. Not compiled here — first build in
  Xcode on your Mac; screenshot any error.

## v2.7.2 update (mirror of Android v2.7.x)
- Tabs: Today / Bookings / Calendar / Enquiries / Production / More.
  Exposing + Album Editing separate; To Do = Exposing + Own only.
- **Two-way Google sync**: same Apps Script Web App URL + token as
  Android. Change app-la panna udane push, sheet (GF tabs) change
  15 seconds-kulla pull. Deletes-um sync aagum (tombstones).
  More → Google Sync → **Sync Now (two-way)**.
- **Old data import**: pazhaya sheet link/ID field. **Green colour
  row = Own → Bookings**, matha names → Exposing, Album columns
  (Person/Function/Group/Solo) irundha tab peru **Sheet2**-naalum
  Album-ku pogum. Re-import duplicate varadhu; munnaadi Exposing-ku
  pona green row Bookings-ku move aagum.
- **Package builder** booking form-la: Single/Double session,
  departments + add-ons tick, price edit, auto Total Amount,
  complimentary note (₹80k / ₹1L mela).
- **Quotation PDF + INVOICE PDF** booking detail-la (discount,
  payment history, Balance Due, BALANCE PENDING / PAID IN FULL).
- Client message exact labels: Booking Details / Booking Status /
  Advance Amount / Function Day Payment / Balance Amount. Team
  names checkbox default OFF.
- Exposing categories: Photo, Video, Candid Photo, Candid Video,
  Help. Location manual entry. Album Final = Group×rate + Solo×rate.
- Always Dark, grey/black Liquid Glass, silver accent, no gold,
  Montserrat font.
- **Reminders**: shoot-ku munnaadi naal evening + payment pending
  notification (permission kekkum first time).
- **More → App Update**: version info. iOS update Xcode vazhiya
  dhaan — free Apple ID-na **7 days-ku oru thadava** Mac-la
  Xcode open panni ▶ Run pannunga, data appadiye irukkum.
- Imported amount romba perusa (₹25 lakh mela) irundha 0 aayidum,
  review note varum.

### Xcode steps (first build)
1. Zip unzip panni `GREYFRAME-CRM/GREYFRAMECRM.xcodeproj` open pannunga.
2. Project → target GREYFRAMECRM → Signing & Capabilities →
   Automatically manage signing → Team: unga Apple ID.
3. iPhone cable connect, Trust, Developer Mode ON
   (Settings → Privacy & Security).
4. Xcode top-la unga iPhone select panni ▶ Run (Cmd+R).
5. "Untrusted Developer" vandha Settings → General → VPN & Device
   Management → Trust.
6. App open panni More → Google Sync-la Android-la use pandra adhe
   URL + token podunga → Sync Now. Data ellame varum.

**Honest limit:** indha machine-la Xcode/swiftc illa, compile panna
mudiyala. First build unga Mac-laye dhaan. Error vandha screenshot
anupunga, fix pandren.

## v3.1.6 update (mirror of Android v3.1.6)
- Splash intro animation: dark glow, GREYFRAME.in fade/scale, thin
  tapered line, tagline typing. Tap panna skip, lag illa.
- Floating pill bottom nav: chinna Apple-style icon + small label,
  touch panna name bubble varum.
- Today pills: All / Own / Exposing / Album. All = Own+Exposing.
  Current date first, upcoming next, previous keezha.
- Old colour theme (#23262C/#0A0A0C/#33373F), crystal-glass cards,
  Montserrat, always Dark, silver/platinum, no gold.
- App icon: GREYFRAME wordmark centre, first/last letter clip aagadhu.
- Album month-only (date illa), imported wrong year one-time heal
  (Dec 2026→Dec 2025, Jan 2027→Jan 2026). Sheet order import-la varum.
- Sync: same Web App URL + token as Android/dashboard. App/dash/sheet
  moonumey two-way. Auto-sync after save, 15s pull, deletes sync.
  Client message total-only, profit private (client-ku pogadhu),
  team names checkbox default OFF.
- Version 3.1.6 (48).

### iPhone install steps (Tanglish)
1. Mac-la zip unzip pannunga.
2. `GREYFRAME-CRM/GREYFRAMECRM.xcodeproj` Xcode-la open pannunga.
3. Project → target GREYFRAMECRM → Signing & Capabilities →
   Automatically manage signing → Team: unga Apple ID.
4. iPhone cable connect, Trust kudunga. Developer Mode ON
   (Settings → Privacy & Security → Developer Mode), restart ketta pannunga.
5. Xcode top-la unga iPhone select panni ▶ Run (Cmd+R).
6. "Untrusted Developer" vandha Settings → General →
   VPN & Device Management → unga Apple ID → Trust.
7. App open: splash varum. More → Google Sync-la Android/dashboard-la
   use pandra adhe Login ID (Web App URL) + Password (token) podunga →
   Sync Now. Data ellame varum. Token chat-la anupaadhinga.
8. Free Apple ID-na 7 days-ku oru thadava Mac-la Xcode ▶ Run
   pannanum, data appadiye irukkum. Paid Developer ($99/year)-na
   1 year / TestFlight.

**Honest limit:** indha machine-la Xcode/swiftc illa, compile panna
mudiyala — brace/paren balance + static check mattum dhaan. First
build unga Mac-laye. Error vandha screenshot anupunga, fix pandren.
