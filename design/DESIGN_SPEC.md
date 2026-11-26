# Daily Basket — UI Design Spec (from Figma Make `App.tsx`)

Source: Figma Make project "Online Grocery App" (React + Tailwind).
Target: Flutter **mobile** app. Ignore the desktop layouts (`DesktopHome`, `DesktopAuth`).
Theme constants live in `lib/theme/app_theme.dart` — always use them, never hard-code colors.

> Business rules come from the PRD, NOT from the Figma prototype.
> The prototype shows "৳40 delivery, free over ৳1,000" — **ignore that**.
> Use the PRD: **৳80 delivery, FREE when subtotal > ৳1,999**.

---

## 1. Design tokens

### Colors
| Token | Hex | Used for |
|---|---|---|
| `primary` | `#00695C` | Buttons, prices, active nav, links, logo text, banner bg |
| `primaryDark` | `#00574C` | Pressed state of primary buttons |
| `accent` | `#FFC928` | "FREE DELIVERY" pill, "Shop Now", discount badge, cart count, bell dot |
| `brandGreen` | `#168A50` | Small uppercase eyebrow labels ("WELCOME BACK"), "FREE" text |
| `background` | `#FFFDF5` | Every screen background (warm cream) |
| `surface` | `#FFFFFF` | Cards, inputs, bottom nav |
| `textPrimary` | `#222222` | Headings, product names |
| `textSecondary` | `#707070` | Sub-headings / body copy |
| `textMuted` | `#888888` | Units, "Delivering to", small meta |
| `textHint` | `#999999` | Placeholders, struck-through old price, divider text |
| `iconGrey` | `#8B8B8B` | Inactive bottom-nav items |
| `border` | `#E6E2D7` | Search bar, chips |
| `inputBorder` | `#DEDACF` | Text fields, Google button |
| `roundButtonBorder` | `#E8E4D9` | 40×40 icon buttons, bottom-nav top border |
| `inputHint` | `#AAAAAA` | Text-field placeholders |
| `pageBackdrop` | `#EDF2EE` | Area outside the centered app column on wide screens |
| `borderCard` | `#EEEADF` | Product cards |
| `divider` | `#E5E1D4` | "OR CONTINUE WITH" lines |
| `mintLight` | `#E2F1E7` | Active nav icon bg, empty-basket icon bg, qty stepper bg in cart |
| `mint` | `#DDEEE6` | Account avatar bg, listing hero card bg |
| `categoryTile` | `#E7F2EA` | Category image frame |
| `productImageBg` | `#F4F2EB` | Product image placeholder |
| `butterLight` | `#FFF4C9` | Location pin square |
| `promoYellow` | `#FFF0B8` | "Weekend special" banner bg |
| `promoBrown` | `#8A6900` | "WEEKEND SPECIAL" eyebrow |
| `promoBrownText` | `#6E5B20` | Weekend-special subtitle |

### Typography
Fonts (from Figma Make `src/index.css`), via the `google_fonts` package:
- **Display = Manrope** (600/700/800): headings, logo text, section titles, banner title. Mostly w800 with tight letter-spacing (≈ −0.04em → Flutter `letterSpacing: -0.8` at 20px).
- **Body = DM Sans** (400/500/600/700): everything else. Set as the app-wide `textTheme`.
Use `AppText.*` from `app_theme.dart`.

| Style | Size | Weight | Notes |
|---|---|---|---|
| Auth title "Sign in to continue" | 28 | 800 display | letterSpacing −1.1 |
| Banner title | 25 | 800 display | height 1.08 |
| Listing hero title | 24 | 800 display | color primary |
| Screen title (My Basket, Account name) | 20 | 800 display | |
| Section title ("Shop by category") | 18 | 800 display | letterSpacing −0.45 |
| Logo text (compact / full) | 17 / 21 | 800 display | color primary |
| Body | 14 | 400 | |
| Product name | 13 | 700 | 1 line, ellipsis |
| Product price | 15 | 700 | color primary, prefix `৳` |
| Eyebrow (WELCOME BACK) | 12 | 700 | UPPERCASE, letterSpacing +1.8, brandGreen |
| Greeting "Good morning, Rifat!" | 12 | 600 | #555 |
| "See All ›" link | 11 | 700 | primary |
| Small meta / unit | 10 | 400 | textMuted |
| Category label | 10 | 600 | #444, centered, max 2 lines |
| Bottom-nav label | 9 | 700 | |
| Discount badge | 9 | 800 | "33% OFF" |

### Spacing & radius (Tailwind → Flutter px)
- Screen horizontal padding: **20**
- Gap between sections: **28** (`mt-7`)
- Grid gap: **12**
- Radius: button/input **16** · small button/chip **12** · product card **20** · product image **16** · category frame **22** (inner image 18) · banner **26** · listing hero **22** · round icon button = circle **40×40**
- Heights: primary button **52** · search bar **48** · header Sign In button **40** · qty stepper **40** (cart stepper **32**) · account menu row **56**
- Shadows (very soft):
  - Search bar: `0 4 18 rgba(34,34,34,.035)`
  - Product card: `0 6 20 rgba(32,74,58,.05)`
  - Cart summary: `0 8 30 rgba(0,60,45,.06)`

### Icons
Thin outline icons, stroke 1.8, rounded caps (Lucide style). Flutter: use `Icons.*_outlined` / `Icons.*_rounded`, or the `lucide_icons` package for the closest match:
home, grid (categories), shopping bag (cart), user, search, map-pin, bell, chevron-right, chevron-left (back), plus, minus, eye / eye-off, filter (sliders), trash.

### Logo
Use the project asset `assets/images/daily_basket_logo.jpg` (rounded 15px corners), 36px compact / 48px full, with "Daily Basket" text next to it. Full version adds the tagline **"FRESH CHOICES. HAPPY LIVING."** (9px, w600, letterSpacing +0.7, brandGreen).

---

## 2. Reusable widgets

| Widget | Spec |
|---|---|
| `RoundIconButton` | 40×40 **rounded square, radius 14** (44×44 min tap target on touch), white, 1px `#E8E4D9`, icon 19–20 `textPrimary` |
| `PrimaryButton` | full width, h52, radius 16, `primary` bg, white 14 w700 text; pressed → `primaryDark`, scale 0.98 |
| `OutlineButton` | h52/48, radius 16, 1px border (`#DEDACF` or `primary`), white bg |
| `AppTextField` | label above (12 w700 `#444`), 7px gap, field h52, radius 16, white, 1px `#DEDACF` (focus: `primary`), text 14 w500 `#222`, placeholder `#AAAAAA`, horizontal padding 16; password field has eye toggle (19px, `#777`) on the right |
| `SearchBar` | h48, radius 16, white, 1px `border`, soft shadow; leading search icon in `primary`; placeholder "Search for fruits, vegetables, groceries..." |
| `SectionHeader` | title (18 display) left, "See All ›" (11 w700 primary) right; 20px side padding, 12px below |
| `ProductCard` | white, radius 20, 1px `borderCard`, padding 10, shadow. Square image (radius 16, bg `productImageBg`), discount badge top-left (accent bg, radius 8, "NN% OFF"). Below (padding 4/12): name, unit, then row: price (+ struck old price 9px) ⟷ add button. Add button: 40×40 radius 12 primary with white `+`. When qty > 0: stepper (h40, radius 12, primary bg, white − qty +). |
| `CategoryTile` | square, radius 22, `categoryTile` bg, padding 4, image radius 18 cover; label 10 w600 below (8px gap) |
| `BottomNav` | white 95% + top border `#E8E4D9`; 4 items: Home, Categories, Cart, Account. Active: icon in `mintLight` rounded-12 pill + `primary` color; inactive `iconGrey`. Label 9 w700. |
| `StatusChip`/`FilterChip` | h~32, radius 12, padding 12×8, 10 w700. Selected: primary bg, white text; unselected: white, 1px border |

Discount % = `round((1 - price / oldPrice) * 100)`; in our DB use the product's effective (discounted) price vs. unit price.

---

## 3. Screens (mobile)

### 3.1 Home (guest + signed-in)
Top to bottom, background `background`:
1. **Header** (padding 20 / top 20 / bottom 12)
   - Left: "Good morning, {firstName}!" (12 w600 #555; guests: "Good morning!") above compact Logo.
   - Right: bell `RoundIconButton` with 8px `accent` dot (white 1px border) at top-right; then either **Sign In** button (h40, radius 12, primary, 12 w700 white, horizontal padding 16) for guests, or a 40px **mint** circle with user icon (primary) when signed in → Account.
   - Below (12px): location row — 32px `butterLight` square radius 12 with pin icon (primary, 17) · "Delivering to" (10, textMuted) / "Dhanmondi, Dhaka" (12 w700, ellipsis) · chevron 14. Use the profile address if signed in.
2. **SearchBar** (margin 20). Typing replaces the content below with "Search results (N)" + 2-column product grid.
3. **Promo banner** (margin 20, top 20, radius 26, `primary` bg, min height 190, padding 24):
   - "FREE DELIVERY" pill (accent bg, 9 w800 #222, full radius, padding 10×4)
   - "Freshness at Your Doorstep" (25 display white, max width ~205)
   - "Shop fresh groceries and everyday essentials." (11, white 75%, height 1.8)
   - "Shop Now" button (accent bg, #222 11 w800, radius 12, padding 16×10) → Vegetables listing
   - Right 42% width: produce photo, cover, fading in from the left (`ShaderMask` with linear gradient transparent → black at 35%).
4. **Shop by category** — 4-column grid, gaps 12 (x) / 20 (y), 8 tiles. "See All" → all-categories listing.
5. **Best Sellers** — 2-column product grid (first 4).
6. **Weekend special** card (margin 20, radius 22, `promoYellow`, padding 20): left — "WEEKEND SPECIAL" (10 w700, +1.2 spacing, promoBrown), "Save up to 20%" (20 display), "On fresh vegetables & fruits" (11 promoBrownText); right — 96×80 photo radius 16. Show only if an admin promotion is live (use its title/percent).
7. **Fresh Arrivals** — horizontal scroll, card width 44% of screen.
8. **Special Offers** — 2-column grid of discounted products.
9. Bottom spacer 112 + `BottomNav(active: home)`.

### 3.2 Sign In / Create Account (one screen, toggled)
Padding 24, top 32, max width 420, centered:
1. Row: back `RoundIconButton` (left, → Home) + centered **full Logo** (with tagline).
2. Hero image (top 28): height 176, radius 30, bg `#DCEFE4`, produce photo cover, overlay gradient left→right `primary` 70% → transparent; bottom-left text (max 150 wide): "Freshness, every day." (20 display white) / "Quality groceries across Dhaka." (11 white 80%).
3. Text block (top 28): eyebrow "WELCOME BACK" / "JOIN DAILY BASKET"; title "Sign in to continue" / "Create your account"; subtitle "Your daily essentials, delivered with care." / "Fresh groceries are only a few taps away."
4. Form (top 24, 16 between fields):
   - Sign-up only: **Full name**, **Phone** (digits only, max 11 — PRD rule) 
   - **Email address** ("name@example.com")
   - **Password** ("Enter your password", eye toggle, min 8 chars — existing rule)
   - Sign-in only: "Forgot Password?" right-aligned (12 w700 primary)
   - **PrimaryButton** "Sign In" / "Create Account" (keep existing Supabase auth logic)
5. Divider row (margin 20): line · "OR CONTINUE WITH" (11, textHint) · line.
6. "Continue with Google" outline button (h52, radius 16, white, border `#DEDACF`, blue "G" #4285F4 in 24px white circle with shadow). **Disabled with "Coming soon" snackbar** until Google OAuth is configured in Supabase.
7. Footer (top 24): "New to Daily Basket? **Create Account**" / "Already have an account? **Sign In**" (14 #666, link w700 primary).

### 3.3 Category listing (Categories tab / tapping a category)
1. Sticky top bar (cream 95%): back button · title (18 display: category or "All Categories") · cart button.
2. Hero card (margin 20, radius 22, `mint`, padding 20): "FARM-FRESH COLLECTION" eyebrow (10 w700 brandGreen) / category name (24 display primary) / "Carefully sourced, quality checked and delivered across Dhaka." (12, #39645A, max width 260).
3. Horizontal chips: All + every category (selected = primary).
4. Row: sort dropdown (Popular, Price: Low to High, Price: High to Low, Newest; h40 radius 12 white border) + "Filter" toggle button. Filter panel (white card radius 16): quick chips "On sale", "Fresh today", "Under ৳100" (`#EDF6F0` bg, primary text).
5. 2-column product grid; empty: "More products are coming soon."
6. `BottomNav(active: categories)`.

### 3.4 Cart — "My Basket"
1. Header: back button + "My Basket" (20 display) / "{n} products selected" (10 textMuted).
2. Items: white card radius 20, 1px border `#EBE7DC`, padding 12: 80×80 image radius 16 · name (14 w700) · unit · row: line total (14 w700 primary) ⟷ stepper (h32, radius 12, `mintLight` bg, primary icons). Respect live stock.
3. Summary card (radius 22, white, shadow, padding 20): Subtotal · Occasion discount (if live promotion) · Delivery fee (**৳80, or "FREE" in brandGreen w700 when subtotal > ৳1,999**) · divider · **Total** (16 w800).
4. "Proceed to Order" PrimaryButton → guests go to Sign In; signed-in → delivery details + payment method (bKash / Bank / Cash on Delivery) → `place_order`.
5. Empty state: 80×80 `mintLight` square radius 28 with bag icon (34) · "Your basket is empty" (20 display) · "Add your daily essentials and they will appear here." (14 #777) · "Start shopping" button.
6. `BottomNav(active: cart)`.

### 3.5 Account
Back button · avatar (64×64 `mint` radius 22, user icon 28 primary) + name (20 display) / email (12 #777) · menu rows (h56, radius 16, white, border `#EBE7DC`, 14 w600, chevron): **My orders** (opens orders + invoice download), Delivery addresses, Payment methods, Help & support, About Daily Basket · "Sign Out" outline button (h48, primary border/text) · `BottomNav(active: account)`. Guests tapping Account → Sign In.

---

## 4. Images
The prototype uses Unsplash photos (free to use). Products must use `products.image_url` from Supabase; the static images below are for banners and category tiles. Load with `Image.network` (or download into `assets/images/` and register in `pubspec.yaml`).

| Slot | URL |
|---|---|
| Home banner + Fruits tile | https://images.unsplash.com/photo-1488459716781-31db52582fe9?auto=format&fit=crop&w=600&q=88 |
| Auth hero + Vegetables tile | https://images.unsplash.com/photo-1550989460-0adf9ea622e2?auto=format&fit=crop&w=800&q=88 |
| Weekend special | https://images.unsplash.com/photo-1611693424421-3db00de93a89?auto=format&fit=crop&w=300&q=85 |
| Fish & Seafood | https://images.unsplash.com/photo-1591902060415-60a251d0ac68?auto=format&fit=crop&w=400&q=85 |
| Meat & Poultry | https://images.unsplash.com/photo-1604503468506-a8da13d82791?auto=format&fit=crop&w=400&q=85 |
| Dairy & Eggs | https://images.unsplash.com/photo-1646834107441-507129033287?auto=format&fit=crop&w=400&q=85 |
| Rice & Grains | https://images.unsplash.com/photo-1586201375761-83865001e31c?auto=format&fit=crop&w=400&q=85 |
| Snacks & Drinks | https://images.unsplash.com/photo-1600271886742-f049cd451bba?auto=format&fit=crop&w=400&q=85 |
| Household Essentials | https://images.unsplash.com/photo-1583947581924-860bda6a26df?auto=format&fit=crop&w=400&q=85 |

Category tiles: match by category **name** (case-insensitive); unknown categories get a `categoryTile` box with a basket icon.

---

## 5. Implementation notes for Flutter
- Constrain the app column to `maxWidth: 520` (`AppSpacing.maxContentWidth`), centered, with `AppColors.pageBackdrop` (`#EDF2EE`) outside it and a soft shadow `0 0 60 rgba(30,74,57,.08)`, so it looks right on Windows/Chrome too.
- Add the font package first: `flutter pub add google_fonts`.
- `BottomNav` = `NavigationBar`-like custom widget inside `Scaffold.bottomNavigationBar`; keep tab state with an `IndexedStack`.
- Keep all existing Supabase logic (auth, `place_order`, `add_items_to_order`, stock checks, My Orders, `InvoiceButton`). This task is visual only.
- Prices always `৳` + integer/2-decimals as now.