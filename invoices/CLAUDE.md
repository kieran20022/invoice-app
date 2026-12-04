# Project Idea

Invoice app. Used for generating invoices for clients. Simple interface where users input client information, services/products being billed, and amounts. The app generates professional invoices that can be sent to clients.

# Features

1. User authentication: Login with Google account via Firebase Authentication.
2. Business information: Input business name, address, contact details, logo, invoice prefix, default tax rate, default payment terms, starting invoice number.
3. Business logo: Upload logo (stored in Firebase Storage) included in PDF invoices.
4. Client information: Input client name, company, address, email, phone.
5. Invoice details: Services/products billed, amounts, notes, terms, tax rate, issue date, due date.
6. Invoice generation: Professional PDF invoice — 3 templates (Modern, Classic, Minimal). Download as PDF or send via email/WhatsApp.
7. Invoice history: List of all invoices with search, filter by status (draft/paid/quotes), and revenue stats. A card is swiped right and up for Contant Betaald, right and down for Pin Betaald, and left to delete. Long-pressing a card starts a selection; the bar that
   replaces the search field shares or downloads the selected PDFs, marks them
   Contant/Pin betaald, or deletes them.
8. Products: Saved product/service list with name, description, price, unit. Organised in categories and optional sub-categories (created when adding a product, or in bulk by long-pressing products in one category and selecting them). Quickly added to invoices. A line's "Omschrijving op
   factuur" tick box on the Producten step prints the product's description
   under its name on the PDF (`InvoiceItem.beschrijving` / `toonBeschrijving`,
   off by default). The ✎ beside it rewrites that description for this
   invoice only (the saved product keeps its own); saving ticks the box,
   clearing it falls back to the product's description, unticked. The ⋮ beside the search field
   shares or downloads the list as a CSV prijslijst
   (`PriceListService.buildCsv`, `.csv`), written to be read by an AI
   assistant; during a selection the bar's share and
   download buttons do the same for just the selected products.
9. Custom one-time products: Custom items added to invoices without saving to product list.
10. Voertuigen: Vehicles currently in the shop, each tied to a "current" invoice. Adding a vehicle (phone number + optional name + plate, geel or blauw)
    immediately creates its invoice in the workshop buffer; tapping the vehicle opens that invoice at the Producten step, and closing the screen persists the items added. The card shows the name when there is one, the number otherwise; a scooter's kenteken is drawn on its plate colour (geel or blauw). The Details step of a vehicle's invoice has a "Preview" button between Terug and Doorgaan that shows the PDF as it stands, without saving. The ⋮ menu has "Concept delen" (shares the still-unnumbered PDF), "Afronden" (takes the vehicle out of the shop, numbers its invoice and releases it into the Facturen tab), "Afronden en delen" (the same, then opens the share sheet for the numbered invoice) and "Verwijderen" (throws the record away — vehicle *and* invoice — so nothing reaches the Facturen tab and no invoice number is used).
    A sliding two-segment switch at the top (`_SlidingSegments`, whose
    highlight follows the `PageController`, so it slides on a tap and tracks a
    swipe) or a horizontal swipe — the pages sit in a `PageView` — switches between two pages: Scooters
    (by kenteken) and Overig (an icon — fiets, scooter, auto or moersleutel,
    `Vehicle.icon` — plus phone + product type + optional framenummer
    and name; the framenummer goes onto the invoice as `clientFramenummer`,
    printed under Type on the PDF) — the same flow, but the invoice carries
    `clientProductType` instead of a kenteken (`Vehicle.kind`).
11. Direct WhatsApp send: When the invoice carries a client phone number, a green "Direct naar <nummer> via WhatsApp" option appears on `email_editor_screen.dart`, opening that contact's chat with the PDF attached. Android only (needs an explicit intent); hidden elsewhere and when WhatsApp is not installed. NOTE: nothing currently navigates to `EmailEditorScreen`, so this option has no entry point in the running app.
    Separately, a phone number shown on an invoice row (Facturen) or a vehicle
    card (when it shows the number for lack of a name) is a link: a tap opens
    that contact's WhatsApp chat, nothing attached (`PhoneLink`,
    `lib/widgets/phone_link.dart` → `WhatsappService.openChat`).
12. Offertes: An "Offerte Maken" button next to "Nieuwe Factuur" on the
    Facturen tab runs the same 4-step flow, but the document is a quote: it
    numbers from its own sequence (`OFF-0001`), says OFFERTE instead of
    BETAALD/TE BETALEN, carries no payment state or payment details, is left
    out of the revenue stats, and its items may be estimated as ranges
    ("1-4 uur arbeid"), which widen the totals into a span. On the Details
    step a quote can be issued as a **Schaderapport** instead, which only
    renames it. Its shared PDF is named after what it is rather than its
    number: `Offerte - Jan - AB-12-CD.pdf`. The badge on its card in the
    Facturen tab converts it into a real invoice, as does swiping its card to
    the right.
13. Send email: Share invoice PDF with subject and message via native share sheet (email clients receive subject + body; WhatsApp receives `*Subject*\n\nMessage`). Optional server-side sending via Firebase Cloud Functions + SMTP.
14. Inkomsten overzicht: An Excel (`.xlsx`) export of a year's invoices,
    downloaded from the ⊞ button in the stats screen. Lists every invoice of
    the chosen year with its VAT split and totals each quarter beside it,
    cumulative through the year. It is saved to the device's Downloads rather
    than shared.
15. Voorraad: An inventory of the products the user picks from Producten
    (labour and other services stay out). A tracked product goes off the
    shelf as soon as it lands on an invoice; while that invoice is unpaid its
    parts sit under "Gereserveerd", and when the invoice is deleted they go
    back on the shelf by themselves — a toast at the top ("4 producten terug in
    voorraad") offers "Producten Verwijderen" for parts that were used after all.
    A supplier's invoice (a webshop order as PDF) can be read in
    (`PurchaseImportScreen`; its receipt button was taken off the Voorraad
    tab, so it currently has no entry point): its lines are matched to the Voorraad's products, without
    an LLM, and reviewed before the quantities are booked onto the stock.
    A product can be made of Voorraad products ("Bestaat uit", e.g. Onderhoud
    → olie, bougies, V-snaar); putting it on an invoice asks which of those
    parts the job used, and only those come off the stock.

# App Workflow

1. User logs in with Google account.
2. On first login, user is prompted to set up business information.
3. User creates invoices via a 4-step flow: Client Info → Template → Items → Details.
4. Invoice is saved to Firestore with an auto-incremented invoice number.
5. User previews the invoice (live PDF preview), then downloads or sends it.
6. User can view all past invoices in the Invoices tab, search/filter, and mark as paid/sent.

# Design

Clean and professional, Material 3. Primary colour: `#2563EB` (blue).

- **Every popup menu opens fast and closes instantly** (asked for several
  times — do not regress it): each `PopupMenuButton` and `showMenu` passes
  `popUpAnimationStyle: AppTheme.menuAnimation` (120 ms in, no animation
  out). `PopupMenuThemeData` cannot set this, so a new menu must pass it too.
- The app bar's tab title slides to the new title on a tab switch, in the
  direction of travel along the bar (`_SlidingTitle`, `home_screen.dart`).
- Two-page switches (Voertuigen: Scooters / Overig, Voorraad: Voorraad /
  Gereserveerd) are one widget, `SlidingSegments`
  (`lib/widgets/sliding_segments.dart`): the highlight slides, following a
  `PageController` when given one, and an icon can carry a badge count.
- Bottom navigation: Invoices | Vehicles | Products | Voorraad | Settings,
  `_SlidingNavBar` in `home_screen.dart`: styled like Material 3's
  `NavigationBar`, but its highlight slides to the new tab (the stock bar
  only fades it in place). The highlight is a layer laid out like a
  destination (pill over a hidden label), so it lines up without measuring. The app bar shows the business name small over
  the current tab's title.
- Theme lives in `AppTheme._build` (`lib/config/theme.dart`), one builder for
  light and dark. Screens use its helpers rather than raw colours:
  `fillOf` (search fields, steppers), `tint` (soft background behind a status
  or icon) and the radii `radiusSm` / `radius` / `radiusLg`. Bottom sheets get
  a drag handle from the theme, so a sheet should not draw its own.
- An invoice card in the Facturen tab is two lines: the kenteken or product
  type (they exclude each other; neither → the client's name) with the amount,
  then the number and the client's phone (`numberLabel · 06 12 34 56 78`) with
  the status pill beside them. The pill is a 34px tap target that opens a
  drop-down menu under it (`_StatusPill`, a `PopupMenuButton`): Concept /
  Contant betaald / Pin betaald with the current one ticked, or a quote's
  "Omzetten naar factuur".
- Sorted by number (the default, either way), the Facturen list is split by
  the issue date's day — "Vandaag", "Gisteren", "Zondag 30 november", with
  the year outside the current one (`_dayLabel`). A day's invoices form one
  connected block (one rounded outline, thin dividers; each row still swipes
  on its own, `grouped: true` on `MovableInvoiceCard`), and the day sits in
  that block's top border the way a filled input field carries its label: the
  outline is an `OutlineInputBorder` painted on top, broken around the
  measured label.
  For scrolling, the block is **not one list item**: every invoice is its own
  `InvoiceGroupRow` that draws its slice of the outline (rounded top + day on
  the first, rounded bottom on the last, sides and a top divider between), so
  `ListView.builder` builds rows lazily instead of a whole day in one frame.
  Per row there is one cheap clip (`ClipRect` / `ClipRRect`, never a path
  clip), no clip or Material of the card's own when grouped, and the status
  pill opens `showMenu` itself rather than being a `PopupMenuButton`, which
  would put a `Tooltip` in every row. Keep it that way: each of those showed
  up as a frame spike when a day block scrolled in. Sorted by amount the days are mixed, so
  there are no days and every invoice is a block of its own.
- The Facturen action buttons sit side by side as round, icon-only buttons
  (offerte icon, + for a new invoice); their names are tooltips. Voertuigen
  (+) and Producten (search, +) use the same round buttons. The status pill's
  menu, like every popup menu, opens in 120 ms and closes instantly.
  Voorraad has the same pair as Producten: a round search button and a
  round + ("Producten toevoegen", stock page only). The invoice flow's
  bottom buttons (create/edit steps, preview's Bewerken / Versturen) are
  icon-only, named by tooltips. Search fields just say "Zoeken".
  Products open their form on a tap of the row; Voorraad counts use one
  −/count/+ stepper pill.
- 4-step Stepper for invoice creation — user can tap back to any previous step.
- Invoice history shows running totals (total, paid, unpaid) and overdue highlighting.
- Facturen tab filter chips: Facturen | Concept | Betaald | Kenteken |
  Product | Offertes — the first lists the invoices, quotes only appear under
  their own chip. Kenteken lists invoices with a `clientKenteken`, Product
  those with a `clientProductType`. A tap picks one chip; a long-press adds
  it to the picked ones (Kenteken + Concept) or takes it off again. Chips
  that cannot hold together — Concept / Betaald / Offertes, and Kenteken /
  Product — replace each other, so Kenteken + Concept, long-press Betaald →
  Kenteken + Betaald (`InvoiceFilters`, `lib/utils/invoice_filters.dart`,
  covered by `test/invoice_filters_test.dart`). The tune button beside the
  search field opens "Uitgebreid filteren" (`advanced_filter_sheet.dart`),
  which narrows what the search and chips list: months of the issue date,
  an amount range incl. BTW (a ranged quote matches when its span reaches
  it), betaalwijze (Contant / Pin / Open, plus "Betaald (oud)" when legacy
  invoices exist; quotes are passed over), klant, text in the lines ("olie")
  and BTW-tarief. Its button counts what the filter keeps, and the tune button's
  badge counts the parts that are set (`AdvancedInvoiceFilter`, covered by
  `test/advanced_filter_test.dart`). While anything narrows the list, a red
  "Wissen" chip leads the pill row and clears chips, extended filter and
  search in one tap. A sort
  button beside the search field orders by number (high-low, the default) or
  amount.
- Invoice numbers auto-generated (e.g. `INV-0001`). Starting number configurable in Settings.

# Technology Stack

- **Flutter** 3.41.9 / Dart 3.11.5 — cross-platform (Android + Web)
- **Firebase** — Auth (Google Sign-In), Cloud Firestore, Firebase Storage
- **pdf** + **printing** packages — PDF generation and in-app preview
- **syncfusion_flutter_pdf** + **file_selector** — reading a supplier invoice PDF's text
- **provider** — state management (`ChangeNotifierProxyProvider` pattern)
- **flutter_dotenv** — Firebase credentials loaded from `.env` asset
- **share_plus** — sharing PDF with subject/text via `Share.shareXFiles`
- **image_picker** — business logo upload
- **Firebase Cloud Functions** (optional, `functions/index.js`) — server-side email via nodemailer/SMTP

# Architecture

## File Structure

```
lib/
  main.dart                    MultiProvider root + _AuthWrapper
  firebase_options.dart        Reads Firebase config from .env
  config/
    theme.dart                 Material 3 theme, AppTheme constants
  models/
    business_info.dart         Business profile + invoice settings
    client.dart                Client contact info
    product.dart               Saved product/service
    invoice.dart               Invoice + InvoiceItem (snapshots, no FK refs)
    vehicle.dart               Vehicle in the shop (phone, name, plate) + invoice id
    inventory.dart             StockHold + stockClaims/stockDelta (inventory maths)
  services/
    auth_service.dart          Google Sign-In (web popup / mobile native)
    firestore_service.dart     CRUD for all Firestore collections
    storage_service.dart       Firebase Storage upload/delete for logo
    pdf_service.dart           3 PDF templates (Modern, Classic, Minimal)
    price_list_service.dart    Prijslijst as CSV (AI-friendly export)
    email_service.dart         shareInvoice() via Share.shareXFiles + cloud function
    excel_service.dart         Inkomsten overzicht: xlsx built as raw OOXML
    purchase_import_service.dart  Supplier invoice PDF → lines → product matches
    download_service.dart      Saves an export to Downloads (per-platform)
    download_service_io.dart   Android MediaStore channel / desktop folder
    download_service_web.dart  Browser download via a blob URL
    whatsapp_service.dart      Direct-to-number WhatsApp share via platform channel
  providers/
    auth_provider.dart         Wraps FirebaseAuth.authStateChanges()
    business_provider.dart     Streams business info; setUserId() pattern
    product_provider.dart      Streams product list; setUserId() pattern
    invoice_provider.dart      Streams history + manages draft state
    vehicle_provider.dart      Streams vehicles in the shop; setUserId() pattern
    inventory_provider.dart    Streams open stock holds (Gereserveerd); restock/write-off
  screens/
    auth/login_screen.dart
    home/home_screen.dart
    business/business_info_screen.dart
    products/products_screen.dart
    invoices/create_invoice_screen.dart
    invoices/invoice_preview_screen.dart
    invoices/invoice_history_screen.dart
    invoices/advanced_filter_sheet.dart    Extended filter (months, amount, klant, ...)
    vehicles/vehicles_screen.dart
    inventory/inventory_screen.dart
    inventory/purchase_import_screen.dart   Review a supplier invoice before booking it
    email/email_editor_screen.dart
  utils/
    price.dart                 Price rounding, money display, decimal input parsing
    phone_format.dart          PhonePairFormatter — pairs digits while typing
functions/
  index.js                     Firebase Cloud Function: sendInvoiceEmail
  package.json
android/
  app/google-services.json     Firebase Android config (gitignored)
  app/build.gradle.kts         Applies com.google.gms.google-services plugin
  settings.gradle.kts          Declares google-services plugin 4.4.2
.env                           Firebase credentials (gitignored)
```

## State Management Pattern

Each provider has a `setUserId(String? userId)` method. `ChangeNotifierProxyProvider` in `main.dart` calls this whenever `AuthProvider` notifies, starting/stopping Firestore stream subscriptions automatically.

## Firestore Structure

```
users/{uid}/
  settings/business        BusinessInfo document (also stores nextInvoiceNumber)
  clients/{id}             Client documents
  products/{id}            Product documents
  vehicles/{id}            Vehicles/products in the shop (kind, phone, name,
                           plate or productType, invoiceId); no `kind` = vehicle
                           Legacy docs carry `ownerName`; read as `name`
  invoices/{id}            Invoice documents (full snapshots, not references)
                           `isQuote: true` marks an offerte
  stockHolds/{invoiceId}   What one invoice took from the inventory
```

Invoice number is auto-incremented via a Firestore transaction on `nextInvoiceNumber` in the business settings document; quotes use `nextQuoteNumber` in the same document.

Deleting the latest document gives its number back: delete 55 and the next
invoice is 55 again (`InvoiceProvider._rollBackNumber` →
`FirestoreService.rollBackCounter`, rule in `rolledBackCounter`,
`lib/utils/invoice_numbering.dart`). The test is whether the number just
below the counter — the last one handed out — was deleted; if so the counter
goes back to just above the highest number left, so 56 then 55 (or both at
once, or 56 after an older gap) all end at 55. A number from the middle of the
list is not reused (that would need renumbering what follows), and a counter
set ahead of the list in Settings is left alone, since the number below it was
never deleted. Invoices deleted this session are remembered in `_deleted`, so
a selection deleted at once agrees on the result.
Covered by `test/invoice_numbering_test.dart`.

## PDF Templates

Documents are written as **PDF 1.4**, not the `pdf` package's 1.5 default:
1.5 stores the cross-reference as a compressed stream, which WhatsApp's
document thumbnailer does not read — it then shows the shared invoice as a
bare filename instead of a page preview. A classic xref table is what ordinary
PDFs carry and nothing here needs 1.5.

Three templates in `pdf_service.dart`. All use `const PdfColor(r, g, b)` float constructors — `PdfColor.fromInt()` is not a const constructor and cannot be used in const contexts.

- **Modern**: Blue header block, alternating row colours, coloured totals
- **Classic**: Full bordered table, traditional layout
- **Minimal**: Clean lines, accent colour totals box

## Offertes

An offerte is an `Invoice` with `isQuote: true` rather than a separate model —
same client snapshot, items, template and PDF. What differs:

- **Numbering** runs off `nextQuoteNumber` / `quotePrefix` (default `OFF`) in
  the business settings, so a quote never consumes an invoice number and
  leaves a gap in the Facturen sequence. The draft carries whichever prefix
  its own sequence uses in `businessInvoicePrefix`, so numbering only has to
  pick the counter.
- **No payment state.** The status badge is a plain "Offerte", the swipe-to-paid
  gesture and the "Markeer als betaald" menu item are gone, and the PDF prints
  OFFERTE where an invoice prints BETAALD / TE BETALEN. The payment details
  block is left off entirely.
- **Not revenue.** The Facturen tab's stats row and `InvoiceStatsScreen` are fed
  the non-quote invoices; the "Offertes" filter chip lists the quotes.
- **Email wording.** `EmailService.renderTemplate` swaps the whole word
  "factuur" for whatever the document is, so the one stored template serves an
  invoice, an offerte and a schaderapport alike.
- **No number on the document.** The header box prints only the date for a
  quote; the number still exists (it identifies the record in the app) but a
  customer identifies a quote by its subject, not a sequence number.
- **No Opmerkingen block.** The notes section is printed on invoices only; on
  a quote the field stays available in the app (and in its preview bar) but
  does not reach the customer's document.
- **Filename.** `Invoice.pdfFilename` leads an invoice with its number but a
  quote with its kind, name and vehicle reference
  (`Offerte - Jan - AB-12-CD.pdf`), which is what a customer recognises. Parts
  that are empty are dropped rather than leaving hanging separators, and
  characters a path cannot carry are replaced.

### Schaderapport

`isDamageReport` is a quote issued as a damage report. It changes nothing but
the wording — `documentLabel` returns "Schaderapport", which then drives the
app-bar title, the PDF heading and badge, the email wording and the filename.
`shortDocumentLabel` is the same thing shortened to "Rapport" for the badge on
an invoice card and for the create flow's "Naar Rapport" button, where
the full word runs past its edge. It is chosen with the
segmented button on the Details step, which only appears for quotes.

### Converting a quote into an invoice

The card's badge in the Facturen tab opens "Omzetten naar factuur"
(`convertQuoteToInvoice`). `InvoiceProvider.convertToInvoice` takes the next
*invoice* number, clears the quote wording and rewrites the snapshot's prefix
to the invoice sequence's. Because an invoice bills an exact quantity, every
estimated range has to be settled first: `_SettleRangesSheet` asks for a number
per ranged item, defaulting to the low bound and validated to stay inside the
span the customer was quoted. Those quantities are applied with
`clearAantalTot`, so the resulting invoice carries no ranges at all. The
converted invoice is dated the day of the conversion (`issueDate` and
`clientDatum`), not the day the quote was drawn up — the same rule the workshop
buffer follows when a vehicle is afgerond.

### Quantity ranges

`InvoiceItem.aantalTot` is an optional upper bound, offered as a second
"Aantal tot" field in the item form on quotes only. It counts as a range just
when it is strictly above `aantal`, so an equal or lower value is stored as no
range at all. A ranged item shows `1-4` in place of the +/- stepper (stepping
one bound would silently change the estimate — edit it in the form instead),
and the document totals gain `...Max` counterparts that `formatAmountRange`
renders as `€12.10 - €48.40`.

## Workshop Buffer

An invoice created for a vehicle is saved with `status: 'werkplaats'`
(`InvoiceProvider.workshopStatus`) instead of `'concept'`. `InvoiceProvider`
exposes two lists:

- `invoices` — everything outside the buffer. This is what the Facturen tab and
  the revenue stats read, so a job still in the shop does not count as an
  invoice yet.
- `allInvoices` — including the buffer. The Voertuigen tab needs it to find a
  vehicle's invoice by id.

Taking a vehicle out of the shop flips its invoice to `'concept'` *before*
deleting the vehicle — a vehicle deleted while its invoice were still buffered
would leave that invoice unreachable from either tab.

The invoice number is assigned when the vehicle leaves the shop, not when it is
booked in (`InvoiceProvider.releaseFromWorkshop`), so a job sitting in the
buffer for days does not burn a number and leave a gap in the Facturen
sequence. While buffered, `invoiceNumber` is empty and `Invoice.numberLabel`
renders it as `Concept` (app bar, vehicle card, PDF, share subject/filename).

The invoice is also *dated* at that moment: `releaseFromWorkshop` stamps
`issueDate` and `clientDatum` with the day the job is finished, not the day the
vehicle was booked in — a car can sit in the shop for days and the customer's
document should carry the completion date. `createdAt` is stamped along with it,
because the Facturen tab is ordered by that field: it records when the invoice
*entered* the list, so a released job sits on top rather than among the invoices
that were made while it was in the shop. Converting a quote
(`convertToInvoice`) restamps it for the same reason.

## Inkomsten Overzicht (Excel)

`ExcelService` (`lib/services/excel_service.dart`) builds the yearly income
overview as an `.xlsx`. It is reached from the grid button in the stats
screen's app bar, which offers every year that has invoices (plus the current
one, even when empty).

The file is **downloaded, not shared**: an overview is opened in a spreadsheet
later rather than sent to someone, so it goes to the device's Downloads and a
snackbar says where it landed. `DownloadService`
(`lib/services/download_service.dart`) picks the way per platform through a
conditional export — Android's MediaStore over the `files` channel, the
browser's own download on web, the Downloads folder on desktop.

The workbook is written as raw OOXML — six small XML parts zipped with
`archive` — rather than through a spreadsheet package: the parts are short, and
writing them here keeps the currency/date formats and the quarter block under
our own control without pulling in a dependency.

- **The list** (columns A-J, one row per invoice): number, date, client,
  kenteken, km stand, ex. VAT, VAT %, VAT, incl. VAT and how it was settled.
  A totals row closes the list.
- **Paid invoices only.** An open invoice is not income, so it is left off
  entirely rather than listed as outstanding; quotes and the workshop buffer
  never reach the overview either. The last column therefore only ever names a
  payment method.
- **Dated and ordered on the payment date** (`Invoice.paymentDate`), not the
  issue date: income counts on the day the money came in, so an invoice
  written in December and paid in January belongs to January — and to the new
  year's overview. Within one day the rows run by invoice number, compared by
  its sequence rather than as text so `F9` sorts before `F10`. An invoice with
  no payment stamp (settled before the stamp existed) falls back to its issue
  date.
- **The quarter block** (columns L-S, beside the first five rows): Q1-Q4 and a
  year total, each with ex. VAT / VAT / incl. VAT, an invoice count, and a
  cumulative running through the year.
- **The sums are formulas**, `SUMIFS` over the date column rather than baked-in
  numbers, so correcting an amount or a date in the list updates the quarters.
- Rows are collected per row number and emitted in order: on a year with fewer
  than four invoices the quarter block runs past the totals row, and Excel
  rejects a sheet whose rows are out of order.
- Dates are Excel serials counted **in UTC** — a local difference across the
  start of summer time is 23 hours and would round the date back a day.
- A repeated export does not overwrite the earlier one: it becomes
  "Inkomsten 2025 (1).xlsx", the way a browser numbers a repeat download.
  MediaStore does this itself; the other platforms do it in code.

Covered by `test/income_overview_test.dart`.

## Prijslijst (CSV)

The Producten tab exports its list as CSV (`text/csv`, `.csv`), not PDF, so it
can be handed to an AI assistant as plain data. It is one flat table, one row
per product: Categorie, Subcategorie, Product, Omschrijving, Eenheid, Prijs
excl. BTW, BTW %, Prijs incl. BTW. Category and sub-category are columns
rather than headings so every row stands on its own (empty for an
uncategorised product); the price headers name the currency as an ISO code
(`Prijs incl. BTW (EUR)`), and amounts are plain numbers with a decimal point
(`12.10`) — no `€` or Dutch comma to misparse. Written as RFC 4180:
comma-separated, CRLF line ends, fields quoted when they hold a comma, quote
or line break. Rows follow the tab's own order. Covered by
`test/price_list_test.dart`.

## Voorraad (Inventory)

A product joins the inventory with `trackStock: true` (the Voorraad tab's
"Producten toevoegen", or the switch in the product form); `stock` is what is
**on the shelf**, already net of what open invoices took. The search field
sits at the top of the tab, above the Voorraad / Gereserveerd switch, and
filters both pages (Gereserveerd on invoice, klant, kenteken and product
names). The stock list is laid out like Producten — the category / sub-category
accordion, in the order set there, with search hits grouped under
"Categorie › Subcategorie" — so a row does not repeat its category. The "Producten
toevoegen" picker uses the same category / sub-category accordion as Producten
(`CategoryHeader` / `SubCategoryHeader` in `widgets/category_selector.dart`),
and each header has a tick box that selects everything under it, showing a
dash when only some of it is selected.

The stock follows the invoices through `stockHolds/{invoiceId}`, a record of
how much of each product that invoice took. `FirestoreService.syncInvoiceStock`
runs after every invoice write in `InvoiceProvider` (save, edit, status,
convert, workshop release, delete) and, in one transaction, reads the invoice
as stored, its hold and the products involved, then moves each product's stock
by the difference between the hold and what the invoice claims now
(`stockClaims` / `stockDelta`). So an edit only moves what changed, however the
invoice got there. It is not awaited — a transaction needs the server and the
invoice save should not wait on it.

- **Quotes take nothing**, nor do hand-typed items (no `productId`) or
  untracked products.
- **Gereserveerd** lists the holds with `settled: false` — invoices not yet
  paid, the workshop buffer included. Paying sets `settled`; moving back out
  of a paid state clears it again.
- **A deleted invoice restocks itself**: `syncInvoiceStock` puts an unpaid
  hold's parts back and drops the hold, returning what went back.
  `InvoiceProvider.deleteInvoice` awaits that (unlike other writes) and hands
  it to `showRestockSnack` (`lib/widgets/restock_snack.dart`): "x producten
  terug in voorraad" with "Producten Verwijderen", which takes them off again
  (`takeStock`, a plain decrement — the invoice is gone, so no hold). The
  toast sits at the top of the screen (an overlay entry, out of the way of
  the bottom navigation), goes after 6 s and can be swiped away; missed, the stock is
  corrected by hand. A paid invoice's hold is dropped on delete — those parts
  were sold. A deleted invoice still in Gereserveerd (restock failed, or from
  before) offers "Terug in voorraad" or "Afschrijven"; `releaseHold` refuses
  while the invoice still exists.
- **A paid invoice without a hold** (paid before the inventory, or before the
  product was tracked) is never claimed, so editing an old invoice does not
  take its parts a second time. An open invoice from before is claimed on its
  next save.
- The −/+ buttons step by the product's own `Product.stockStep` (⋮ →
  Stapgrootte; written only by `setProductStockStep`, not by `toMap`, so the
  product form leaves it alone), else by the default `BusinessInfo.stockStep`
  (Instellingen → Voorraad: 0,1 / 0,25 / 0,5 / 1 / 2 / 5 / 10, default 1); `formatStock` rounds to three
  decimals so 0,1 steps do not show float noise. A category's (or search
  group's) stock rows form one connected block, the same `InvoiceGroupRow`
  (`lib/widgets/group_row.dart`) the Facturen days use.
- Product form saves write back the latest stock unless it was retyped, and
  the +/- buttons use `FieldValue.increment`, so neither clobbers a count an
  invoice changed meanwhile.

Covered by `test/inventory_test.dart`.

### Products made of parts

`Product.components` lists the Voorraad products a product can be made of,
picked under "Bestaat uit" in the product form (`showComponentPicker`,
`lib/widgets/parts_sheet.dart`). A job rarely uses all of them, so the choice
is made per invoice line: adding such a product from the picker opens
`showPartsSheet`, and the line stores what was used as `InvoiceItem.parts`
(`ItemPart`: product id, name, quantity for the *whole line*, not per unit).
The item row shows the parts and reopens the sheet when tapped.

`stockClaims` adds the parts to what the invoice takes (alongside the line's
own product if that is tracked), and `invoiceProductIds` hands them to
`syncInvoiceStock`, so holds, Gereserveerd, restock and write-off treat them
like any other line. Only components that still exist and are tracked are
offered; a part recorded earlier stays on the line even if its product has
left the list.

### Inkoopfactuur inlezen (purchase import)

**No entry point at the moment** — the receipt button beside "Producten
toevoegen" was removed; the service, screen and tests remain. It asked for a
PDF (`file_selector`) and booked a supplier's delivery onto the stock. It is all
rules, no LLM (`lib/services/purchase_import_service.dart`):

- **Text.** `pdfRows` extracts the words with `syncfusion_flutter_pdf` and
  lays them out in rows by their position: words sharing a baseline are one
  row whatever text object drew them, and a wide gap becomes a tab (column
  break). A scanned invoice has no text and yields nothing. Runs through
  `compute`. Syncfusion is pinned at 33.2.13: later releases need `xml` 7,
  which the `pdf` package in use here does not allow. It is under
  Syncfusion's community licence (free for small businesses).
- **Lines.** `parsePurchaseRows` keeps rows with an amount and descriptive
  words, dropping any with a bookkeeping word (totaal, btw, verzendkosten,
  korting, factuurnummer, ...). The quantity is the one spelled out ("2x",
  "3 stuks", "Aantal: 5"), else a whole number that times one amount gives
  another (unit price × quantity = total), else a number leading the row,
  else 1. A description on the row above its numbers, and an article number
  on the row below, are picked up.
- **Matching.** `matchScore` gives 1 when the shop's wording was confirmed
  for that product before (`Product.supplierNames`), 0.95 when an article
  code on the line appears in the product's name or description (dashes and
  spaces ignored), and otherwise compares words — mostly how much of the
  product name the line covers. Words with digits (sizes, grades) only count
  when equal. A line is proposed at `matchThreshold` (0.5) or above.
- **Review.** `PurchaseImportScreen` lists every line with its match, badge
  (Onthouden / Zeker / Controleren / Niet herkend) and quantity; any line can
  be re-pointed to another Voorraad product, best matches first, or left out.
  "Bijboeken" writes one batch (`receiveDelivery`): a `FieldValue.increment`
  per product and the confirmed wording appended to `supplierNames` with
  `arrayUnion`. That is why `saveProduct` merges rather than overwrites:
  `supplierNames` is not in `toMap`, so the product form leaves it alone.

Covered by `test/purchase_import_test.dart`, including a round-trip through a
PDF built with the `pdf` package.

## Money and Number Input

`formatMoney` (`lib/utils/price.dart`) is the single money formatter: thousands
grouped with a non-breaking space (`€1 234,56`, `€250 000 000`), so an amount
never wraps mid-number. `decimals` drops to 0 for the stats/summary tiles and
`decimalSeparator` is `,` on the PDF (Dutch convention) and `.` on screen.
`formatAmountRange` builds a quote's span out of it. Covered by
`test/money_format_test.dart`.

`parseDecimalInput` is the reverse: it reads a typed number with either
separator (`8,25` and `8.25` both give 8.25), since a Dutch keyboard offers a
comma while `double.tryParse` only accepts a point. Every numeric field parses
through it; fields holding decimals use `numberWithOptions(decimal: true)`.

## Invoice States

`paidAt` records *when* an invoice was settled. It is stamped by
`FirestoreService.updateInvoiceStatus`, the one write both the card's swipe and
the preview's menu go through, and cleared again when an invoice moves back out
of a paid state — `Invoice.paidAtFor(status)` decides which. `paymentDate` is
what to read: `paidAt`, or the issue date when there is none (an open invoice,
or one settled before the stamp existed). The Inkomsten overzicht dates and
orders by it.


`status` carries how an invoice was settled, not just that it was:
`Invoice.paidCash` (`'contant'`) and `Invoice.paidCard` (`'pin'`) next to
`'concept'` and the workshop buffer's `'werkplaats'`. `'betaald'` is the older
paid state, from before the method was recorded, and still counts everywhere.

- `Invoice.isPaid` is what every "is this settled" check reads — revenue stats,
  the Betaald filter chip, the PDF's BETAALD / TE BETALEN badge. Never compare
  `status` to `'betaald'` directly.
- `Invoice.statusLabel` renders the state for the app ("Contant betaald"),
  used by the card badge, the preview's badge and its snackbar.
- Colours follow the method and live in one place, `AppTheme.cash` (green
  `#10B981`) and `AppTheme.card` (violet `#8B5CF6`) — violet rather than the
  app's blue because the pin line runs alongside the blue "Totaal" line on the
  stats chart. Used by the swipe panel, both status badges and the stats
  screen.

The stats screen covers one or more months, picked in the title's month grid
(toggled on and off, across years, applied with "Toepassen"; "Hele jaar" ticks
the shown year). The chart is always day by day: the selected months' days are
laid end to end in calendar order (loose months sit side by side, without the
gap between them). With several months the axis labels where each month starts
and the tooltip shows the date.

The stats screen keeps the two apart throughout: separate chart lines (with
the paid line split in two), a Contant and a Pin card under Analyse showing
what came in each way, and their own rows in the status breakdown. Invoices
carrying the older `'betaald'` state count towards the paid total but towards
neither method, and get their own breakdown row only when there are any.

A "Kenteken / Product" section splits the same invoices by what they were
for: a Kenteken card (invoices with a `clientKenteken`) and a Product card
(a `clientProductType` and no kenteken — an invoice with both counts as a
vehicle, as the card, PDF and email lead with the kenteken), each with its
total and count. Invoices with neither get an "Overig" line under the cards,
shown only when there are any.

Tapping a stat goes back to the Facturen tab listing the invoices behind it:
the stats screen pops with an `InvoiceListFilter` (chips, extended filter,
search) that `InvoiceHistoryScreen._openStats` applies, always carrying the
selected months. Totaal / Aantal → just the months; Betaald and the Betaald %
card → the Betaald chip; Openstaand → betaalwijze Open; Contant / Pin (cards
and status rows) → that betaalwijze; Concept → the Concept chip; Kenteken /
Product → their chip; Grootste factuur → its number in the search; a top
klant → that klant. Gemiddeld and BTW afdracht stand for no set of invoices
and are not tappable.

Covered by `test/invoice_status_test.dart`.

## Swipeable Invoice Cards

A card in the Facturen tab acts on the swipe itself — there is nothing to tap
afterwards (`MovableInvoiceCard`,
`lib/screens/invoices/movable_invoice_card.dart`). The direction is the
choice:

- **Right and up** → Contant Betaald.
- **Right and down** → Pin Betaald.
- **Left** → delete, which asks for confirmation.

While the finger is down, the panel behind the card shows both payment
options and fills in the half the swipe is currently aimed at, so letting go
never surprises. A swipe shorter than the threshold, or one to the right with
no up or down to it, springs back and does nothing. A quote passes neither
payment action; it passes `swipeRight` instead, so a right swipe at any angle
converts it into an invoice (`convertQuoteToInvoice`, the badge's own flow,
ranges and confirmation included). The panel behind it is one blue "Factuur"
block that fills in once the swipe is far enough to act.

Details worth keeping:

- The gesture is a **horizontal** drag, so the list still scrolls normally. A
  horizontal recognizer zeroes the vertical delta, so the up/down half is read
  off `globalPosition.dy` against where the swipe started, not off `delta`.
- `verticalThreshold` (8px) is what keeps a dead-straight swipe from picking a
  payment method by rounding noise.
- The `AnimationController` is built in `initState`, not lazily: a card that is
  never swiped would otherwise have its controller created by its own
  `dispose()`, which throws.

### Selecting cards

A long-press ticks a card and puts the list into selection mode: taps toggle
cards instead of opening them, the badge menus go inert, and the swipe is off
(`swipeEnabled: false`) so a stray drag cannot pay or delete a card on the
side. A bar stands in for the search field and filter chips, with select-all
(the list as currently filtered), **share** (one document goes out exactly as
the preview's "Versturen" sends it; several go out together through
`EmailService.shareInvoices` - `ACTION_SEND_MULTIPLE` on Android, each URI
granted like a single share - under a subject listing their numbers, since the
email template speaks about one invoice), **download** (each PDF saved to Downloads
through `DownloadService` under its `pdfFilename`), **mark paid** (Contant or
Pin; quotes are skipped, and invoices already paid that way are left alone so
they keep their `paidAt`) and **delete** (one confirmation for the lot). Back
or the ✕ ends the selection.

Covered by `test/movable_card_test.dart`, which drives the real gestures.

## Phone Input

`PhonePairFormatter` (`lib/utils/phone_format.dart`) groups a number's digits in
pairs (`06 12 34 56 78`) while it is typed, keeping a leading `+` intact. The
grouping is cosmetic: the vehicle form strips the spaces before saving, so
Firestore and `WhatsappService` only ever see the compact number. The formatter
tracks the caret by counting the digits ahead of it rather than its raw offset,
so inserting mid-number does not throw the cursor to the end. Covered by
`test/phone_pair_test.dart`.

## Saving to Downloads (Android)

An app cannot write to the public Downloads by opening a path, so the export
goes through a second channel (`com.bliksemit.Invoices/files`, method
`saveToDownloads`) in the same MainActivity:

- **Android 10+** writes through `MediaStore.Downloads` with `IS_PENDING` set
  while the bytes go in — no permission needed, and MediaStore numbers a
  repeated filename itself. The name it actually stored is read back and
  returned, so the snackbar does not claim a name it did not use.
- **Android 9 and below** has no MediaStore Downloads collection: the file is
  written straight into the public directory, which needs
  `WRITE_EXTERNAL_STORAGE` (declared with `maxSdkVersion="28"`). The permission
  is requested and the save resumed from `onRequestPermissionsResult`; both
  outcomes answer the channel call, so it never hangs on a dismissed dialog.

## Direct WhatsApp Send

The share sheet cannot preselect a recipient, so sending to a known number uses
a platform channel (`com.bliksemit.Invoices/whatsapp`) handled in
`android/app/src/main/kotlin/com/bliksemit/Invoices/MainActivity.kt`:

- `isAvailable` — is `com.whatsapp` or `com.whatsapp.w4b` installed. The
  `<package>` entries in the manifest's `<queries>` are required for this to
  see them on Android 11+.
- `shareFileToNumber` — `ACTION_SEND` with the PDF as `EXTRA_STREAM` (through
  the existing `${applicationId}.provider` FileProvider), `setPackage(...)`, and
  the undocumented `jid` extra (`<number>@s.whatsapp.net`) that opens that
  contact's chat rather than WhatsApp's picker.

- `openChat` — `ACTION_VIEW` on `https://wa.me/<number>`, aimed at the
  installed WhatsApp so the chat opens directly; without WhatsApp the same
  link goes to the browser. On web `openChat` opens the link in a new tab
  (`lib/services/external_link.dart`, a conditional export like
  `DownloadService`). The number takes its own tap inside the card, and is
  plain text while the list is selecting, so the tap then toggles the card.
  Covered by `test/phone_link_test.dart`.

`WhatsappService.normalizePhone()` converts numbers as typed into the
digits-only international form (`06-12345678` → `31612345678`); a leading `+`
means the number already carries its own country code. Default country code is
`31`.

WhatsApp drops `EXTRA_TEXT` when a document is attached, so the message is
copied to the clipboard for the user to paste — same as the plain share flow.

## Email / Share

On **Android** `EmailService.shareInvoice()` opens the share sheet through our
own channel (`com.bliksemit.Invoices/share`, method `shareFile` in
MainActivity) instead of share_plus. The difference that matters is the URI
permission: `FLAG_GRANT_READ_URI_PERMISSION` on the intent lasts only as long
as the activity that received it, while WhatsApp renders the PDF's page
preview on a background worker afterwards — with only the intent flag it is
left with the filename and no preview. MainActivity therefore also calls
`grantUriPermission` for every package that resolves the send intent (resolved
against the plain intent, not the chooser, which resolves to the system picker
alone). The direct-to-number send grants the same way.

Two things about the intent decide whether WhatsApp shows a page preview of
the PDF or only its filename:

- **No caption for WhatsApp.** A send carrying a document *and* `EXTRA_TEXT`
  is a captioned share, which WhatsApp lists as a bare filename; the document
  alone gets the preview. `EXTRA_REPLACEMENT_EXTRAS` on the chooser drops the
  text for the WhatsApp packages only, so every other app in the sheet still
  gets the subject and body. Nothing is lost — WhatsApp discards the caption
  regardless, which is why the message goes to the clipboard to paste. The
  direct-to-number send leaves the text off for the same reason.
- **The document as `ClipData` too**, not only `EXTRA_STREAM`: that is how a
  file manager hands a document over, and it carries the name and type with
  the attachment instead of leaving the receiver to query for them.

Elsewhere, and if the channel call fails, it falls back to `Share.shareXFiles`
(share_plus 10.1.4 static API — no `SharePlus`/`ShareParams` classes in this
version):

```dart
Share.shareXFiles([XFile.fromData(pdfBytes, ...)], subject: subject, text: text);
```

Text is formatted as `*Subject*\n\nMessage` so WhatsApp renders the subject bold. Email clients receive subject via `Intent.EXTRA_SUBJECT`.

## Android

- `android/app/google-services.json` must be present (gitignored).
- SHA-1 debug fingerprint must be registered in Firebase Console under the Android app.
- Get debug SHA-1: `keytool -list -v -keystore %USERPROFILE%\.android\debug.keystore -alias androiddebugkey -storepass android`
- Package name: `com.bliksemit.Invoices`
- Version is `MAJOR.MINOR` in tenths (4.9 → 5.0): pubspec holds `4.3.0+43`
  (build number MAJOR*10+MINOR), Android shows `4.3`. Bump with
  `dart run tool/bump_version.dart`. `flutter build apk --release` also writes
  `build/app/outputs/flutter-apk/Invoices_4.3.apk`, a copy of
  `app-release.apk` (a copy, not a rename, because the Flutter tool expects
  `app-release.apk` and fails the build without it).
- Google Services Gradle plugin (4.4.2) is declared in `settings.gradle.kts` and applied in `app/build.gradle.kts`.

## Web

The `.env` app ID must be the **web** app ID (`1:...:web:...`), not the Android one. Create a Web app in Firebase Console if needed.

## Cloud Functions (optional)

Requires Firebase Blaze (pay-as-you-go) plan.

```bash
cd functions
npm install
firebase functions:config:set smtp.host="smtp.sendgrid.net" smtp.port="587" smtp.user="apikey" smtp.pass="YOUR_KEY" smtp.from="you@domain.com"
firebase deploy --only functions
```

Then set `CLOUD_FUNCTION_BASE_URL` in `.env`.
